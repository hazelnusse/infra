{ config, ... }:
let
  inherit (config.flake.modules.nixos) homebox;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      imports = [ homebox ];
      sops.secrets.homebox-oidc-secret = { };
      services.homebox = {
        settings.HBOX_OIDC_CLIENT_ID = "6a033cd6-e1ca-4985-b7ea-e55541f54b17";
        secrets.HBOX_OIDC_CLIENT_SECRET = config.sops.secrets.homebox-oidc-secret.path;
      };
    };
}
