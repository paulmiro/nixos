{
  config,
  lib,
  pkgs,

  private,
  versions,
  ...
}:
let
  cfg = config.paul.norish;
  version = versions.norish;
  serviceName = "norish";
  dataDir = "/var/lib/" + serviceName;
  port = 19116;
  domain = private.domains.norish;
in
{
  options.paul.norish = {
    enable = lib.mkEnableOption "norish";
    enableNginx = lib.mkEnableOption "nginx for norish";
  };

  config = lib.mkIf cfg.enable {
    paul.docker.enable = true;

    systemd.services.${serviceName} = {
      description = "norish docker-compose service";
      wantedBy = [ "multi-user.target" ];
      after = [
        "docker.service"
        "docker.socket"
      ];
      serviceConfig = {
        WorkingDirectory = "${./compose}";

        ExecStart =
          let
            envFile = pkgs.writeText "norish.env" ''
              DATA_DIR=${dataDir}
              PORT=${toString port}
              AUTH_URL=https://${domain}/
            '';
            secretsEnvFile = config.clan.core.vars.generators.norish.files.env.path;
          in
          "${pkgs.docker}/bin/docker compose --env-file ${envFile} --env-file ${secretsEnvFile} up --build";
        ExecStop = "${pkgs.docker}/bin/docker compose down";
        Restart = "on-failure";
      };
    };

    systemd.tmpfiles.rules = [
      "d ${dataDir}            0700  root   root   - -"
      "d ${dataDir}/norish     0700  65532  65532  - -"
      "d ${dataDir}/valkey     0700  999    999    - -"
      "d ${dataDir}/postgres   0700  70     70     - -"
    ];

    clan.core.vars.generators.norish = {
      files.env.secret = true;

      runtimeInputs = [ pkgs.openssl ];

      script = ''
        cat << EOF > $out/env
        OBSCURA_CDP_TOKEN=$(openssl rand -hex 32)
        EOF
      '';
    };

    services.nginx.virtualHosts."${domain}" = lib.mkIf cfg.enableNginx {
      enableACME = true;
      forceSSL = true;
      enableDyndns = true;
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        enableGeoIP = true;
        proxyWebsockets = true;
      };
    };

    disko.devices.zpool = {
      blitz.datasets."apps/${serviceName}" = {
        type = "zfs_fs";
        mountpoint = dataDir;
        options.mountpoint = dataDir;
      };
    };

    clan.core.state.norish = {
      useZfsSnapshots = true;
      folders = [
        dataDir
      ];
      servicesToStop = [ "${serviceName}.service" ];
    };
  };
}
