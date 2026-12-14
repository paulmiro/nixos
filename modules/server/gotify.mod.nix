{
  config,
  lib,

  private,
  ...
}:
let
  cfg = config.paul.gotify;
in
{
  options.paul.gotify = {
    enable = lib.mkEnableOption "enable gotify server";

    enableNginx = lib.mkEnableOption "enable nginx reverse proxy for gotify";
    port = lib.mkOption {
      description = "internal port for gotify server";
      type = lib.types.port;
      default = 34501;
    };
    domain = lib.mkOption {
      description = "domain for gotify server";
      type = lib.types.str;
      default = private.domains.gotify;
    };
  };

  config = lib.mkIf cfg.enable {

    services.gotify = {
      enable = true;
      environment = {
        GOTIFY_SERVER_PORT = cfg.port;
        GOTIFY_DEFAULTUSER_NAME = "admin";
      };
      environmentFiles = [ config.clan.core.vars.generators.gotify.files.env.path ];
    };

    clan.core.vars.generators.gotify = {
      prompts.password.description = "Gotify Default User (admin) Password (see bw)";
      prompts.password.type = "hidden";
      prompts.password.persist = false;

      files.env.secret = true;

      script = ''
        echo "
        GOTIFY_DEFAULTUSER_PASS="$(cat $prompts/password)"
        " > $out/env
      '';
    };

    services.nginx.virtualHosts."${cfg.domain}" = lib.mkIf cfg.enableNginx {
      enableACME = true;
      forceSSL = true;
      enableDyndns = true;
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString cfg.port}";
        proxyWebsockets = true;
      };
    };

    clan.core.state.gotify = {
      useZfsSnapshots = config.paul.zfs.enable;
      useRsyncCopy = !config.paul.zfs.enable;
      folders = [ "/var/lib/private/gotify-server" ];
      servicesToStop = [ "gotify-server.service" ];
    };

    disko.devices.zpool.blitz.datasets."apps/gotify-server" = {
      type = "zfs_fs";
      mountpoint = "/var/lib/private/gotify-server";
      options.mountpoint = "/var/lib/private/gotify-server";
    };

  };
}
