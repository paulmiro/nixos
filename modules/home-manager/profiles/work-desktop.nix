{
  pkgs,
  ...
}:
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
