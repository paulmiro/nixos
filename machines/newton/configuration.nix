{
  pkgs,

  inputs,
  ...
}:
{
  imports = [
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
  ];

  paul = {
    common-desktop.enable = true;
    laptop.enable = true;
    gnome.enable = true;
    grub.enable = true;
    docker.enable = true;
    gaming.enable = true;
    kanidm.enableClient = true;
    tor-client.enable = true;
    qmk.enable = true;

    ramdash.client.enable = true;
    ramdash.client.memoryType = "lpddr5";
  };

  clan.core.networking.targetHost = "newton";

  clan.core.state.home = {
    folders = map (path: "/home/paulmiro/" + path) [
      "Documents"
      "Downloads"
      "Desktop"
      "Pictures"
      "Projects"
      "Videos"
      "Music"
    ];
  };

  networking = {
    networkmanager = {
      enable = true;
      plugins = with pkgs; [ networkmanager-openvpn ];
    };
  };

  # being able to build aarm64 stuff
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
    extraUpFlags = [
      "--accept-routes"
      "--operator=paulmiro"
    ];
  };

  boot.loader.grub.configurationLimit = 25;

  boot.zswap.enable = true;
  swapDevices = [
    {
      device = "/swap/swapfile";
      size = 32 * 1024;
    }
  ];
  boot.kernelParams = [ "resume_offset=116663552" ];
  boot.resumeDevice = "/dev/mapper/luks-43c4b67b-f086-473d-ab86-c7ebea3d96e7";

  boot.loader.grub2-theme.screenSize = "tall2.8k";

  networking.networkmanager.ensureProfiles.profiles = {
    "40C3" = {
      connection = {
        id = "40C3";
        type = "wifi";
      };
      wifi = {
        mode = "infrastructure";
        ssid = "40C3";
      };
      wifi-security = {
        auth-alg = "open";
        key-mgmt = "wpa-eap";
      };
      "802-1x" = {
        anonymous-identity = "40C3";
        eap = "ttls;";
        identity = "paulmiro";
        password = "very-secure-password";
        phase2-auth = "pap";
        altsubject-matches = "DNS:radius.c3noc.net";
        ca-cert = "${builtins.fetchurl {
          url = "https://letsencrypt.org/certs/isrgrootx1.pem";
          sha256 = "sha256:1la36n2f31j9s03v847ig6ny9lr875q3g7smnq33dcsmf2i5gd92";
        }}";
      };
      ipv4 = {
        method = "auto";
      };
      ipv6 = {
        addr-gen-mode = "default";
        method = "auto";
      };
    };
  };

  # disabled for closure size
  # specialisation = {
  #   jovian.configuration = {
  #     paul.jovian.enable = true;
  #   };

  #   niri.configuration = {
  #     paul.gnome.enable = pkgs.lib.mkForce false;
  #     paul.niri.enable = true;
  #   };
  # };
}
