{
  config,
  lib,

  inputs,
  private,
  ...
}:
let
  cfg = config.paul.friend-bet;
  port = 19112;
  domain = private.domains.friend-bet;
  name = private.misc.friend_bet_name;
in
{
  imports = [
    inputs.friend-bet.nixosModules.friend-bet
  ];

  options.paul.friend-bet = {
    enable = lib.mkEnableOption "enable friend-bet";
    openFirewall = lib.mkEnableOption "open firewall for friend-bet";
    enableNginx = lib.mkEnableOption "activate nginx proxy";
  };

  config = lib.mkIf cfg.enable {

    services.friend-bet = {
      enable = true;
      inherit port name;
      adminName = "Paul";
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ port ];

    services.nginx.virtualHosts."${domain}" = lib.mkIf cfg.enableNginx {
      enableACME = true;
      forceSSL = true;
      enableDyndns = true;
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        enableGeoIP = true;
        geoIpCountries = [ "DE" ];
        proxyWebsockets = true;
      };
    };

    clan.core.state.friend-bet = {
      useZfsSnapshots = config.paul.zfs.enable;
      useRsyncCopy = !config.paul.zfs.enable;
      folders = [ "/var/lib/private/friend-bet" ];
      servicesToStop = [ "friend-bet.service" ];
    };

    disko.devices.zpool.blitz.datasets."apps/friend-bet" = {
      type = "zfs_fs";
      mountpoint = "/var/lib/private/friend-bet";
      options.mountpoint = "/var/lib/private/friend-bet";
    };

  };
}
