{ self, lib, ... }:
let
  withFakeData =
    name: job:
    if self.nixosConfigurations ? ${name} then
      (self.nixosConfigurations.${name}.extendModules {
        modules = [ { paul.private.useFakeData = true; } ];
      }).config.system.build.toplevel
    else
      job; # the dev shell
in
{
  # Same jobs as `ci`, see docs/adr/0001-build-with-fake-private-data.md
  flake.gradientJobs = lib.mapAttrs (_system: lib.mapAttrs withFakeData) self.ci;
}
