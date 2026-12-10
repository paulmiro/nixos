{
  config,
  lib,
  pkgs,

  inputs,
  private,
  ...
}:
let
  cfg = config.paul.work;
in
{
  imports = [
    inputs.betternix.homeModules.default
  ];

  options.paul.work = {
    enable = lib.mkEnableOption "enable work stuff";
  };

  config = lib.mkIf cfg.enable {
    betternix.ssh.enable = true;
    betternix.packages.enable = true;

    paul.ghostty.enableSshTerminfoFix = true;

    programs.git.includes = [
      {
        condition = "gitdir:~/source/";
        contents = {
          user.name = "Paul Mika Rohde";
          user.email = private.emails.work;

          lfs."https://git.bettertec.internal".locksverify = false;
        };
      }
    ];

    programs.zsh = {
      shellAliases = {
        ng = "npm run ng --";
      };
    };

    programs.ssh.settings = {
      "betterbuild" = {
        IdentityFile = "~/.ssh/id_ed25519_pr";
      };
      "git.bettertec.internal" = {
        IdentityFile = "~/.ssh/id_ed25519_pr";
      };
    };

    dconf.settings = {
      "org/gnome/shell" = {
        favorite-apps = lib.mkForce [
          "com.mitchellh.ghostty.desktop"
          "org.gnome.Nautilus.desktop"
          "zen.desktop"
          "chromium-browser.desktop"
          "code.desktop"
          "intellij-idea.desktop"
          "dbeaver.desktop"
          "discord.desktop"
          "thunderbird.desktop"
        ];
      };
    };
    home.packages = with pkgs; [
      subversionClient
      # rapidsvn

      keepassxc

      android-studio
      dbeaver-bin
      jetbrains.idea

      nodejs

      lemminx

      steam-run-free

      (writeShellScriptBin "clone" ''
        set -euo pipefail
        repoName=$1
        repoPath=~/source/''${repoName}
        if [ -e ''${repoPath} ]; then
          echo "Path already taken"
          exit 1
        fi
        git clone "ssh://forgejo@git.bettertec.internal/bettertec/''${repoName}" "''${repoPath}"
      '')

      (writeShellScriptBin "cpr" ''
        cp ~/source/report-common/target/typescript-generator/report-common.d.ts ~/source/better-wms/src/app/common/report-common.d.ts
        npx prettier --write ~/source/better-wms/src/app/common/report-common.d.ts
      '')
      (writeShellScriptBin "cpw" ''
        cp ~/source/wms-backend/target/typescript-generator/wms-backend.d.ts ~/source/better-wms/src/app/common/wms-backend.d.ts
        npx prettier --write ~/source/better-wms/src/app/common/wms-backend.d.ts
      '')
      (writeShellScriptBin "cpt" ''
        cp ~/source/track-backend/target/typescript-generator/track-backend.d.ts ~/source/better-track/src/app/common/track-backend.d.ts
        npx prettier --write ~/source/better-track/src/app/common/track-backend.d.ts
      '')
    ];
  };
}
