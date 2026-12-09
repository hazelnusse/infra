{ lib, ... }:
{
  flake.modules.nixos.server = {
    time.timeZone = "America/Los_Angeles";
    services.automatic-timezoned.enable = lib.mkForce false;
    services.fwupd.enable = lib.mkForce false;
    zramSwap.enable = true;

    documentation.enable = false;
    environment.defaultPackages = [ ];
    system.tools.nixos-rebuild.enable = false;
    nixpkgs.flake = {
      setFlakeRegistry = false;
      setNixPath = false;
    };
  };
}
