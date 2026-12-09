{ config, ... }:
let
  inherit (config.flake.modules.nixos) withings-sync;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      imports = [ withings-sync ];
      sops.secrets.withings-sync-env = { };
      systemd.services.withings-sync.serviceConfig.EnvironmentFile =
        config.sops.secrets.withings-sync-env.path;
    };
}
