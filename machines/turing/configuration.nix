{
  pkgs,
  ...
}:
{
  paul = {
    common-server.enable = true;
    systemd-boot.enable = true;

    tailscale = {
      enable = true;
      exitNode = true;
    };

    zfs = {
      enable = true;
      maxArcGB = 40;
    };

    nginx = {
      enable = true;
    };

    kanidm = {
      enableClient = true;
      enableServer = true;
      enableMailSender = true;
    };

    immich = {
      enable = true;
      enableNginx = true;
    };

    jellyfin = {
      enable = true;
      enableNginx = true;
      enableQuickSync = true;
    };

    tracearr = {
      enable = true;
      enableTailscaleService = true;
    };

    audiobookshelf = {
      enable = true;
      enableNginx = true;
    };

    seerr = {
      enable = true;
      enableNginx = true;
    };
    qbittorrent = {
      enable = true;
      enableTailscaleService = true;
    };
    qui = {
      enable = true;
      enableTailscaleService = true;
    };
    sabnzbd = {
      enable = true;
      enableTailscaleService = true;
    };
    radarr = {
      enable = true;
      enableTailscaleService = true;
    };
    sonarr = {
      enable = true;
      enableTailscaleService = true;
    };
    prowlarr = {
      enable = true;
      enableTailscaleService = true;
    };
    umlautadaptarr = {
      enable = true;
    };

    hedgedoc = {
      enable = true;
      enableNginx = true;
    };

    librespeedtest = {
      enable = true;
      enableNginx = true;
    };

    filebrowser-quantum = {
      enable = true;
      enableNginx = true;
    };

    garage = {
      enable = true;
      enableAdminUI = true;
    };

    couchdb = {
      enable = true;
    };

    minecraft-servers = {
      ftb-skies-2 = {
        # enable = true;
      };
    };

    bentopdf.enable = true;

    ramdash.client.enable = true;
    ramdash.client.memoryType = "ddr5";

    norish = {
      enable = true;
      enableNginx = true;
    };

    forgejo.enableRunner = true;

    gradient.enable = true;
  };

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  environment.systemPackages = with pkgs; [
    intel-gpu-tools
  ];
}
