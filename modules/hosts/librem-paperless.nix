{ config, ... }:
let
  inherit (config.flake.modules.nixos) paperless;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    let
      providers = {
        openid_connect.APPS = [
          {
            provider_id = "pocket-id";
            name = "Pocket ID";
            client_id = "0bd439a2-73bc-4d14-a490-4e8670d8b937";
            secret = config.sops.placeholder.paperless-oidc-secret;
            settings = {
              server_url = "https://id.${config.homelab.domain}";
              oauth_pkce_enabled = true;
              scope = [
                "openid"
                "profile"
                "email"
                "groups"
              ];
            };
          }
        ];
      };
    in
    {
      imports = [ paperless ];
      sops.secrets.paperless-oidc-secret = { };
      sops.templates."paperless.env" = {
        owner = config.services.paperless.user;
        content = ''
          PAPERLESS_SOCIALACCOUNT_PROVIDERS='${builtins.toJSON providers}'
        '';
      };
      services.paperless.environmentFile = config.sops.templates."paperless.env".path;
    };
}
