{
  config,
  lib,
  pkgs,

  private,
  versions,
  ...
}:
let
  cfg = config.paul.kanidm;
  domain = private.domains.kanidm; # not set as an option because it should never be changed
  origin = "https://${domain}";
  version = versions.kanidm;
  package = pkgs."kanidm_${lib.versions.major version}_${lib.versions.minor version}";
in
{
  options.paul.kanidm = {
    enableServer = lib.mkEnableOption "enable kanidm server";
    enableMailSender = lib.mkEnableOption "enable kanidm mail sender";
    enableClient = lib.mkEnableOption "enable kanidm client";
    enablePam = lib.mkEnableOption "enable kanidm PAM integration";
    enablePamSsh = lib.mkEnableOption "enable ssh via kanidm PAM integration";

    disableLdaps = lib.mkEnableOption "disable ldaps in kandim";
    openHttpsFirewall = lib.mkEnableOption "open kanidm https port in the firewall";
    openLdapsFirewall = lib.mkEnableOption "open kanidm ldaps port in the firewall";

    httpsPort = lib.mkOption {
      description = "internal https port for kanidm";
      type = lib.types.port;
      default = 8443; # pretty much arbitrary
    };

    ldapsPort = lib.mkOption {
      description = "ldaps port for kanidm";
      type = lib.types.port;
      default = 636;
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.enableServer || cfg.enableClient || cfg.enablePam || cfg.enableMailSender) {
      services.kanidm = {
        inherit package;
      };
    })
    (lib.mkIf cfg.enableServer {
      services.kanidm.server = {
        enable = true;
        settings = {
          version = "2";
          inherit origin domain;
          bindaddress = (if cfg.openHttpsFirewall then "[::]" else "[::1]") + ":" + toString cfg.httpsPort;
          ldapbindaddress = lib.mkIf (!cfg.disableLdaps) (
            (if cfg.openLdapsFirewall then "[::]" else "[::1]") + ":" + toString cfg.ldapsPort
          );
          http_client_address_info.x-forward-for = [ "::1" ];
          tls_chain = "/var/lib/kanidm/cert.pem";
          tls_key = "/var/lib/kanidm/key.pem";
          db_fs_type = if config.paul.zfs.enable then "zfs" else "other";
        };
      };

      services.nginx.virtualHosts.${domain} = {
        enableACME = true;
        forceSSL = true;
        enableDyndns = true;
        locations."/" = {
          proxyPass = "https://[::1]:${toString cfg.httpsPort}";
        };
      };

      security.acme.certs.${domain} = {
        postRun = ''
          cp -Lv {cert,key}.pem /var/lib/kanidm
          chown root:kanidm /var/lib/kanidm/{cert,key}.pem
          chmod 040 /var/lib/kanidm/{cert,key}.pem
        '';
        reloadServices = [ "kanidm.service" ];
      };

      networking.firewall.allowedTCPPorts = [
        (lib.mkIf cfg.openHttpsFirewall cfg.httpsPort)
        (lib.mkIf cfg.openLdapsFirewall cfg.ldapsPort)
      ];

      clan.core.state.kanidm = {
        useZfsSnapshots = true;
        folders = [ "/var/lib/kanidm" ];
        servicesToStop = [ "kanidm.service" ];
      };
    })

    (lib.mkIf cfg.enableMailSender {
      systemd.services.kanidm-mail-sender = {
        description = "kanidm mail sender";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ] ++ lib.optional cfg.enableServer "kanidm.service";
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = "30s";
          DynamicUser = true;
          ProtectSystem = "strict";
          PrivateTmp = true;
          ExecStart = "${package}/bin/kanidm-mail-sender -m \${CREDENTIALS_DIRECTORY}/config.toml";
          LoadCredential = [
            "config.toml:${config.clan.core.vars.generators.kanidm-mail-sender.files."config.toml".path}"
          ];
        };
      };

      clan.core.vars.generators.kanidm-mail-sender = {
        prompts.token.description = "kanidm mail sender service account token";
        prompts.token.persist = true;
        prompts.mail_password.description = "kanidm mail sender smtp password";
        prompts.mail_password.persist = true;

        files."config.toml".secret = true;

        script = ''
          cat << EOF > $out/config.toml
          token = "$(cat $prompts/token)"

          instance_display_name = "${private.misc.kanidm_display_name}"

          instance_url = "https://${domain}"

          mail_from_address = "${private.emails.kanidm}"
          mail_reply_to_address = "${private.emails.kanidm}"
          mail_relay = "smtps://smtp.tem.scaleway.com:2465"
          mail_username = "c52ca0ec-bf9b-47eb-bd55-e7d037ff18de"
          mail_password = "$(cat $prompts/mail_password)"
          EOF
        '';
      };
    })

    (lib.mkIf cfg.enableClient {
      services.kanidm.client = {
        enable = true;
        settings = {
          uri = origin;
        };
      };
    })

    (lib.mkIf cfg.enablePam {
      services.kanidm.unix = {
        enable = true;
        settings = {
          kanidm.pam_allowed_login_groups = [ "pam_${config.networking.hostName}_users" ];
          default_shell = "${pkgs.shadow}/bin/nologin";
          # home dir is created at /mnt/home_mount_prefix/{uuid}
          # this directory must exist!
          home_mount_prefix = "/mnt/kanidm_home/";
          home_attr = "uuid";
          # and symlinked to /home/{name}
          home_prefix = "/home/";
          home_alias = "name";
        };
      };

      services.kanidm.client.settings = {
        uri = origin;
      };

      # ensure home directory creation works (/home is included by default)
      systemd.services.kanidm-unixd-tasks = {
        serviceConfig = {
          BindPaths = [
            (lib.removeSuffix "/" config.services.kanidm.unix.settings.home_mount_prefix)
          ];
        };
      };

      # workaround for "/bin/bash does not exist" error
      systemd.services.kanidm-unixd = {
        serviceConfig = {
          BindReadOnlyPaths = [
            "/bin"
            "/usr/bin"
          ];
        };
      };
      system.activationScripts.link-shells-to-bin = ''
        ln -sf ${pkgs.bash}/bin/bash /usr/bin/bash
        ln -sf ${pkgs.zsh}/bin/zsh /usr/bin/zsh
      ''; # we could add more here, but for now that would only hurt closure size
    })

    (lib.mkIf cfg.enablePamSsh {
      # workaround for nixpkgs/issues/94653 (error: Unsafe AuthorizedKeysCommand "/nix/store/[...]": bad ownership or modes for directory /nix/store)
      security.wrappers."kanidm_ssh_authorizedkeys" = {
        source = "${package}/bin/kanidm_ssh_authorizedkeys";
        owner = "root";
        group = "root";
      };
      services.openssh = {
        authorizedKeysCommand = "/run/wrappers/bin/kanidm_ssh_authorizedkeys %u";
        authorizedKeysCommandUser = "nobody";
      };
    })
  ];
}
