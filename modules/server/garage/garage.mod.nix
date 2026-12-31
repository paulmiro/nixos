{
  config,
  lib,
  pkgs,

  private,
  ...
}:
let
  cfg = config.paul.garage;
  package = pkgs.garage_2;
  s3domain = private.domains.garage-s3;
  ports = import ./ports.nix;
in
{
  options.paul.garage = {
    enable = lib.mkEnableOption "Garage";
  };

  config = lib.mkIf cfg.enable {

    services.garage = {
      enable = true;

      inherit package;

      settings = {
        replication_factor = 1;
        db_engine = "sqlite";
        compression_level = "none"; # zfs handles compression
        disable_scrub = true; # zfs handles scrub

        rpc_bind_addr = "[::1]:${toString ports.rpc}";
        rpc_public_addr = "[::1]:${toString ports.rpc}";

        s3_api = {
          api_bind_addr = "[::1]:${toString ports.s3}";
          root_domain = s3domain;
          s3_region = "de";
        };

        s3_web = {
          # must be accessible through tailscale
          bind_addr = "0.0.0.0:${toString ports.web}";
        };

        admin = {
          api_bind_addr = "[::1]:${toString ports.admin}";
          metrics_require_token = true;
          # garage-ui requires this to exist in the config file. gets overwritten by env.
          admin_token = lib.mkIf cfg.enableAdminUI "dummy";
        };
      };

      environmentFile = config.clan.core.vars.generators.garage.files.env.path;
    };

    systemd.services.garage.serviceConfig = {
      DynamicUser = false;
      ProtectSystem = "strict";
      User = "garage";
      Group = "garage";
      ReadWritePaths = [
        "/var/lib/garage"
      ];
    };

    users.users.garage = {
      isSystemUser = true;
      group = "garage";
      home = "/var/lib/garage/meta";
    };
    users.groups.garage = { };
    users.users.paulmiro.extraGroups = [ "garage" ];

    systemd.tmpfiles.settings."10-garage" =
      let
        ownedDir.d = {
          age = "-";
          mode = "0750";
          user = "garage";
          group = "garage";
        };
      in
      {
        "/var/lib/garage" = ownedDir;
        "/var/lib/garage/meta" = ownedDir;
        "/var/lib/garage/data" = ownedDir;
      };

    clan.core.vars.generators.garage = {
      files.env.secret = true;

      runtimeInputs = [ pkgs.openssl ];

      script = ''
        echo "
        GARAGE_ADMIN_TOKEN="$(openssl rand -hex 32)"
        GARAGE_METRICS_TOKEN="$(openssl rand -hex 32)"
        GARAGE_RPC_SECRET="$(openssl rand -hex 32)"
        " > $out/env
      '';
    };

    environment.systemPackages = [
      # secrets are not in the config file, so we wrap the package for cli usage
      (pkgs.writeScriptBin "garage" ''
        set -euo pipefail
        source ${config.clan.core.vars.generators.garage.files.env.path}
        export GARAGE_ADMIN_TOKEN GARAGE_METRICS_TOKEN GARAGE_RPC_SECRET
        ${lib.getExe package} "$@"
      '')
    ];

    security.acme.certs.${s3domain} = {
      domain = s3domain;
      extraDomainNames = [ "*.${s3domain}" ];
      group = "nginx";
      dnsProvider = "cloudflare";
      environmentFile = config.clan.core.vars.generators.cloudflare-dyndns.files.env.path;
    };

    services.nginx.virtualHosts.${s3domain} = {
      serverAliases = [ "*.${s3domain}" ];
      enableACME = false;
      useACMEHost = s3domain;
      forceSSL = true;
      enableDyndns = true;
      locations."/" = {
        proxyPass = "http://[::1]:${toString ports.s3}";
      };
    };

    disko.devices.zpool = {
      blitz.datasets."apps/garage_meta" = {
        type = "zfs_fs";
        mountpoint = "/var/lib/garage/meta";
        options.mountpoint = "/var/lib/garage/meta";
      };
      tank.datasets."garage_data" = {
        type = "zfs_fs";
        mountpoint = "/var/lib/garage/data";
        options.mountpoint = "/var/lib/garage/data";
        options.compression = "lz4";
        options."com.sun:auto-snapshot" = "true";
      };
    };

    clan.core.state.garage = {
      useZfsSnapshots = true;
      folders = [
        "/var/lib/garage/meta"
        "/var/lib/garage/data"
      ];
      servicesToStop = [ "garage.service" ];
    };
  };
}
