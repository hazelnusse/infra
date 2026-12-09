{ lib, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      packages = lib.optionalAttrs (system == "aarch64-linux") {
        rpi-eeprom = pkgs.raspberrypi-eeprom.override {
          flashrom = pkgs.flashrom.overrideAttrs (_: {
            # Drop this override once flashrom's check is fixed upstream --
            # it may not be needed for future firmware updates.
            doCheck = false;
          });
        };
      };
    };
}
