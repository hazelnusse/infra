{ config, ... }:
let
  inherit (config.flake.modules.nixos) actual;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      imports = [ actual ];
      sops.secrets.actual-oidc-secret = { };
      services.actual.settings.openId.client_id = "3e239a2d-8a8b-449e-8841-dbcb23abf146";
      systemd.services.actual = {
        environment.ACTUAL_OPENID_CLIENT_SECRET_FILE = "%d/oidc-client-secret";
        serviceConfig.LoadCredential = [
          "oidc-client-secret:${config.sops.secrets.actual-oidc-secret.path}"
        ];
      };
    };
}
