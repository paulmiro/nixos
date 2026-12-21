{
  config,
  lib,
  pkgs,

  private,
  ...
}:
let
  cfg = config.paul.forgejo;
  vars = config.clan.core.vars.generators;

  serviceName = "forgejo";
  username = "git";
  dataDir = "/var/lib/" + serviceName;

  domain = private.domains.forgejo;
  port = 19117;
in
{
  options.paul.forgejo = {
    enable = lib.mkEnableOption "forgejo";
    enableNginx = lib.mkEnableOption "nginx for forgejo";
  };

  config = lib.mkIf cfg.enable {
    services.forgejo = {
      enable = true;
      package = pkgs.forgejo;
      user = username;
      group = username;
      stateDir = dataDir;
      database.type = "sqlite3";
      lfs.enable = true;

      settings = {
        DEFAULT.APP_NAME = domain;

        server = {
          DOMAIN = domain;
          ROOT_URL = "https://${domain}/";
          HTTP_ADDR = "127.0.0.1";
          HTTP_PORT = port;
          LANDING_PAGE = "login";
        };

        service = {
          ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
          ENABLE_INTERNAL_SIGNIN = false;
          REGISTER_EMAIL_CONFIRM = true;
          ENABLE_NOTIFY_MAIL = true;
          DEFAULT_KEEP_EMAIL_PRIVATE = true;
        };
        "service.explore".REQUIRE_SIGNIN_VIEW = true;

        oauth2_client.USERNAME = "preferred_username";

        ui.SHOW_USER_EMAIL = false;

        session.PROVIDER = "db";

        repository = {
          ENABLE_PUSH_CREATE_USER = true;
          ENABLE_PUSH_CREATE_ORG = true;
          DEFAULT_REPO_UNITS = "repo.code,repo.releases,repo.issues,repo.pulls,repo.actions";
          DEFAULT_MIRROR_REPO_UNITS = "repo.code,repo.releases,repo.issues";
        };

        indexer.REPO_INDEXER_ENABLED = true;

        actions.DEFAULT_ACTIONS_URL = "github";

        mailer = {
          ENABLED = true;
          PROTOCOL = "smtps";
          SMTP_ADDR = "smtp.tem.scaleway.com";
          SMTP_PORT = 2465;
          USER = "225369c0-b5fe-4de6-ab42-6c234818fa60"; # scaleway project id
          FROM = "${domain} <account@${domain}>";
        };
      };

      secrets.mailer.PASSWD = vars.forgejo.files.smtp-password.path;
    };

    users.users.${username} = {
      home = dataDir;
      useDefaultShell = true;
      group = username;
      isSystemUser = true;
    };
    users.groups.${username} = { };

    systemd.services.forgejo = {
      # for ssh auth for push mirrors
      path = [ pkgs.openssh ];

      serviceConfig.LoadCredential = [
        "oidc-client-secret:${vars.forgejo.files.oidc-client-secret.path}"
      ];
    };

    clan.core.vars.generators.forgejo = {
      prompts.oidc-client-secret.description = "Forgejo OIDC Client Secret (kanidm)";
      prompts.oidc-client-secret.type = "hidden";
      prompts.oidc-client-secret.persist = true;

      prompts.smtp-password.description = "Forgejo SMTP Password (Scaleway TEM)";
      prompts.smtp-password.type = "hidden";
      prompts.smtp-password.persist = true;
    };

    services.nginx.virtualHosts."${domain}" = lib.mkIf cfg.enableNginx {
      enableACME = true;
      forceSSL = true;
      enableDyndns = true;
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        proxyWebsockets = true;
      };
    };

    disko.devices.zpool.blitz.datasets = {
      "apps/${serviceName}" = {
        type = "zfs_fs";
        mountpoint = dataDir;
        options.mountpoint = dataDir;
      };
    };

    clan.core.state.forgejo = {
      useZfsSnapshots = true;
      folders = [
        dataDir
      ];
      servicesToStop = [ "${serviceName}.service" ];
    };
  };
}
