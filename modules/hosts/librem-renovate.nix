{ config, ... }:
let
  inherit (config.flake.modules.nixos) renovate;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      imports = [ renovate ];
      sops.secrets.renovate-github-app-key = { };
      systemd.services.renovate.serviceConfig.LoadCredential = [
        "github-app-key:${config.sops.secrets.renovate-github-app-key.path}"
      ];
    };
}
