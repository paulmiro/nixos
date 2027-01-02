{
  description = "My NixOS infrastructure";

  inputs = {
    ### Essentials

    # Nix Packages collection & NixOS
    # https://github.com/nixos/nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # A collection of NixOS modules covering hardware quirks.
    # https://github.com/NixOS/nixos-hardware
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nixos-hardware.inputs.nixpkgs.follows = "nixpkgs";

    # Manage a user environment using Nix
    # https://github.com/nix-community/home-manager
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    ### Tools for managing NixOS infrastructure

    # Modular flake attributes
    # https://github.com/hercules-ci/flake-parts
    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";

    import-tree.url = "github:vic/import-tree";

    pkgs-by-name-for-flake-parts.url = "github:drupol/pkgs-by-name-for-flake-parts";

    # Manage networks of machines
    # https://clan.lol
    clan-core.url = "https://git.clan.lol/clan/clan-core/archive/main.tar.gz";
    clan-core.inputs.nixpkgs.follows = "nixpkgs";
    clan-core.inputs.flake-parts.follows = "flake-parts";

    disko-zfs.url = "github:numtide/disko-zfs";
    disko-zfs.inputs.nixpkgs.follows = "nixpkgs";
    disko-zfs.inputs.flake-parts.follows = "flake-parts";
    disko-zfs.inputs.disko.follows = "clan-core/disko";

    # Declarative NixOS MicroVMs
    # https://github.com/microvm-nix/microvm.nix
    microvm.url = "github:microvm-nix/microvm.nix";
    microvm.inputs.nixpkgs.follows = "nixpkgs";

    # NixOS on the Windows Subsystem for Linux
    # https://github.com/nix-community/NixOS-WSL
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    nixos-wsl.inputs.nixpkgs.follows = "nixpkgs";

    # NixOS on the Android Virtualization Framework
    nixos-avf.url = "github:nix-community/nixos-avf";
    nixos-avf.inputs.nixpkgs.follows = "nixpkgs";

    # NixOS on the Steam Deck, or for a SteamOS-like experience on other devices
    jovian.url = "github:Jovian-Experiments/Jovian-NixOS";
    jovian.inputs.nixpkgs.follows = "nixpkgs";

    # Work stuff, needs sops-nix, but that is included in clan
    betternix.url = "github:paulmiro/betternix";
    betternix.inputs.nixpkgs.follows = "nixpkgs";

    ### Packages outside of nixpkgs

    zen-browser.url = "github:youwen5/zen-browser-flake";
    zen-browser.inputs.nixpkgs.follows = "nixpkgs";

    grub2-themes.url = "github:paulmiro/grub2-themes";
    grub2-themes.inputs.nixpkgs.follows = "nixpkgs";

    nix-minecraft.url = "github:Infinidoge/nix-minecraft";
    nix-minecraft.inputs.nixpkgs.follows = "nixpkgs";

    git-agecrypt-armor.url = "github:paulmiro/git-agecrypt-armor";
    # git-agecrypt-armor.inputs.nixpkgs.follows = "nixpkgs";

    direnv-instant.url = "github:Mic92/direnv-instant";
    direnv-instant.inputs.nixpkgs.follows = "nixpkgs";

    useful-api.url = "github:paulmiro/useful-api";
    useful-api.inputs.nixpkgs.follows = "nixpkgs";

    friend-bet.url = "github:paulmiro/friend-bet";
    friend-bet.inputs.nixpkgs.follows = "nixpkgs";

    ifah.url = "github:paulmiro/immich-federation-at-home";
    ifah.inputs.nixpkgs.follows = "nixpkgs";

    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    wrapper-modules.url = "github:BirdeeHub/nix-wrapper-modules";
    wrapper-modules.inputs.nixpkgs.follows = "nixpkgs";

    decky-store-proxy.url = "github:paulmiro/decky-store-proxy";
    decky-store-proxy.inputs.nixpkgs.follows = "nixpkgs";

    ecampus-scraper.url = "github:paulmiro/ecampus-scraper";
    ecampus-scraper.inputs.nixpkgs.follows = "nixpkgs";

    gradient.url = "github:wavelens/gradient/latest";
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      {
        lib,
        withSystem,
        ...
      }:
      let
        import-all = import ./import-all.nix { inherit lib inputs; };
      in
      {
        systems = [
          "x86_64-linux"
          "aarch64-linux"
        ];

        imports = [
          inputs.clan-core.flakeModules.default
          inputs.home-manager.flakeModules.home-manager
          inputs.pkgs-by-name-for-flake-parts.flakeModule
          # Each <name>.flake.nix is a flake-parts module
          (inputs.import-tree (i: i.initFilter (lib.hasSuffix ".flake.nix")) ./modules)
        ];

        flake.overlays.default =
          final: prev:
          withSystem prev.stdenv.hostPlatform.system (
            { config, ... }:
            {
              paulmiro = config.packages;
            }
          );

        # Each <name>.mod.nix file anywhere in ./modules becomes .#nixosModules.<name>
        flake.nixosModules = import-all "mod";

        # Each <name>.hm.nix file anywhere in ./modules becomes .#homeModules.<name>
        flake.homeModules = import-all "hm";

        perSystem =
          {
            pkgs,
            system,
            ...
          }:
          {
            formatter = pkgs.nixfmt-tree;

            # Each ./pkgs/<name>/package.nix becomes .#packages.<system>.<name>
            pkgsDirectory = ./pkgs;

            devShells.default = pkgs.mkShell {
              packages =
                let
                  mkRebuildScript =
                    name: operation:
                    (pkgs.writeShellScriptBin name ''
                      set -euo pipefail
                      hostname=''${1:-$(hostname)}
                      if [[ $hostname != $(hostname) ]]; then
                        echo "WARNING: Rebuilding configuration for \"$hostname\" on \"$(hostname)\""
                      fi
                      ${pkgs.nix-output-monitor}/bin/nom build .#nixosConfigurations.$hostname.config.system.build.toplevel -o result-rebuild
                      ${pkgs.nixos-rebuild}/bin/nixos-rebuild --sudo --no-reexec ${operation} --store-path $(readlink -e result-rebuild)
                    '');
                in
                [
                  (mkRebuildScript "rebuild" "switch")
                  (mkRebuildScript "rebuild-boot" "boot")

                  inputs.git-agecrypt-armor.packages.${system}.default
                  (pkgs.writeShellScriptBin "init-git-agecrypt" ''
                    set -euo pipefail
                    if [[ ! -e ~/.ssh/id_ed25519 ]]; then
                      echo ~/.ssh/id_ed25519 not found
                      exit 1
                    fi
                    git-agecrypt config add -p modules/private/private.json -i ~/.ssh/id_ed25519
                    git-agecrypt init
                    git reset --hard
                    sed -i -E 's|/nix/store/[^/]*/bin/git-agecrypt|git-agecrypt|g' .git/config
                  '')

                  inputs.clan-core.packages.${system}.clan-cli
                  (pkgs.writeShellScriptBin "rollout" "${
                    inputs.clan-core.packages.${system}.clan-cli
                  }/bin/clan machines update $@")
                ];
            };
          };
      }
    );
}
