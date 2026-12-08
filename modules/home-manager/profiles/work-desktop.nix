{
  pkgs,
  ...
}:
let
  # TODO temp fix until nixos/nixpkgs/596428 is in unstable
  discord = pkgs.discord.override {
    unwrappedDiscord = pkgs.discord.unwrappedDiscord.overrideAttrs (old: {
      nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.jq ];
      postInstall = (old.postInstall or "") + ''
        for app in $out/opt/*/; do
          jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
            "$app/resources/build_info.json" > build_info.json
          install -m444 build_info.json "$app/resources/build_info.json"
        done
      '';
    });
  };
in
{
  config = {
    paul = {
      work.enable = true;

      vscode.enable = true;
      ghostty.enable = true;

      gnome-settings.wallpaper = "dino-frieren.jpg";

      browsers = {
        chromium = true;
        firefox = true;
        zen = true;
      };
    };

    xdg.autostart = {
      enable = true;
      entries = with pkgs; [
        "${discord}/share/applications/discord.desktop"
        "${thunderbird-bin}/share/applications/thunderbird.desktop"
      ];
    };

    # Install these packages for my user
    home.packages = with pkgs; [
      bruno
      discord
      element-desktop
      gnome-solanum # pomodoro timer
      gparted
      karere # whatsapp client
      krita
      obs-studio
      obsidian
      oneko
      onlyoffice-desktopeditors
      qrtool
      signal-desktop
      sl
      spotify
      switcheroo
      textpieces
      thunderbird-bin

      paulmiro.nato
    ];
  };
}
