{
  config,
  lib,

  self,
  ...
}:
let
  cfg = config.paul.private;
in
{
  options.paul.private.useFakeData = lib.mkEnableOption "fake private data, makes the system impossible to activate";

  config = {
    _module.args.private =
      if cfg.useFakeData then fromTOML (builtins.readFile ./fake_private.toml) else self.private;

    system.preSwitchChecks = lib.mkIf cfg.useFakeData {
      fakePrivateData = ''
        echo "This system was built with fake private data and must not be activated." >&2
        exit 1
      '';
    };
  };
}
