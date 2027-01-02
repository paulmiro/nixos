{
  private,
  ...
}:
{
  paul = {
    common-server.enable = true;
    systemd-boot.enable = true;

    zfs = {
      enable = true;
      maxArcGB = 4;
    };

    tailscale = {
      enable = true;
      exitNode = true;
    };

    nginx = {
      enable = true;
    };

    uptime-kuma = {
      enable = true;
      enableNginx = true;
    };

    gotify = {
      enable = true;
      enableNginx = true;
    };

    microsocks = {
      enable = true;
      openFirewall = true;
    };

    useful-api.enable = true;

    friend-bet = {
      enable = true;
      enableNginx = true;
    };

    garage = {
      enableWebProxy = true;
      webProxyDomains = [
        "*.${private.domains.personal}"
        private.domains.shitpost-1
      ];
    };

    forgejo = {
      enable = true;
      enableNginx = true;
    };

    gradient.enableProxy = true;

    ramdash.server.enable = true;

    ramdash.client.enable = true;
    ramdash.client.memoryType = "ddr4";
  };

  services.qemuGuest.enable = true;
}
