{ config, ... }:
let
  inherit (config.flake.modules.nixos) immich;
in
{
  configurations.nixos.librem.module =
    { config, pkgs, ... }:
    {
      imports = [ immich ];
      sops.secrets.immich-oidc-secret = { };
      services.immich = {
        settings = {
          oauth = {
            clientId = "d66f53ea-0d70-46cc-bbbc-0a7bb1c58d3a";
            clientSecret._secret = config.sops.secrets.immich-oidc-secret.path;
          };
          ffmpeg = {
            accel = "vaapi";
            accelDecode = true;
          };
        };
        accelerationDevices = [ "/dev/dri/renderD128" ];
        environment.LIBVA_DRIVER_NAME = "iHD";
      };
      hardware.graphics = {
        enable = true;
        extraPackages = [ pkgs.intel-media-driver ];
      };
      users.users.immich.extraGroups = [
        "render"
        "video"
      ];
    };
}
