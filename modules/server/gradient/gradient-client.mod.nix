{
  config,
  lib,

  private,
  ...
}:
let
  nixCfg = config.paul.nix-common;
  domain = private.domains.gradient;

  # does not exist until `clan vars generate turing` has been run
  publicKeyFile =
    config.clan.core.settings.directory
    + "/vars/per-machine/turing/gradient-cache-main/public-key/value";
in
{
  config = lib.mkMerge [
    (lib.mkIf config.services.tailscale.enable {
      # connect directly instead of through the proxy
      networking.hosts.${private.tailscale_ips.turing} = [ domain ];
    })

    (lib.mkIf (nixCfg.enable && !nixCfg.disable-cache && builtins.pathExists publicKeyFile) {
      nix.settings = {
        substituters = [ "https://${domain}/cache/main?priority=10" ];
        trusted-public-keys = [ (lib.trim (builtins.readFile publicKeyFile)) ];
      };
    })
  ];
}
