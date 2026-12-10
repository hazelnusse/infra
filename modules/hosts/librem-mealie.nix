{ config, ... }:
let
  inherit (config.flake.modules.nixos) mealie;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      imports = [ mealie ];
      sops.secrets.mealie-oidc-secret = { };
      sops.templates."mealie.env".content = ''
        OIDC_CLIENT_SECRET=${config.sops.placeholder.mealie-oidc-secret}
      '';
      services.mealie = {
        settings.OIDC_CLIENT_ID = "3fe4b836-3ed5-4974-9d8a-b7f5cca6ecc1";
        credentialsFile = config.sops.templates."mealie.env".path;
      };
    };
}
