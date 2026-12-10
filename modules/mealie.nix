{
  flake.modules.nixos.mealie =
    { config, ... }:
    let
      port = 9000;
      inherit (config.homelab) domain;
      dataDir = "/var/lib/private/mealie";
    in
    {
      services.mealie = {
        enable = true;
        listenAddress = "127.0.0.1";
        inherit port;
        settings = {
          BASE_URL = "https://mealie.${domain}";
          ALLOW_SIGNUP = false;
          ALLOW_PASSWORD_LOGIN = false;
          OIDC_AUTH_ENABLED = true;
          OIDC_CONFIGURATION_URL = "https://id.${domain}/.well-known/openid-configuration";
          OIDC_SIGNUP_ENABLED = true;
          OIDC_REQUIRES_EMAIL_VERIFICATION = false;
          OIDC_USER_GROUP = "family";
          OIDC_ADMIN_GROUP = "admins";
          OIDC_PROVIDER_NAME = "Pocket ID";
          OIDC_AUTO_REDIRECT = true;
          OIDC_REMEMBER_ME = true;
        };
      };

      services.caddy.virtualHosts."mealie.${domain}".extraConfig = ''
        respond /api/auth/token 403
      '';

      homelab.services.mealie = {
        inherit port;
        description = "Mealie: recipes and meal plans";
        backupPaths = [ dataDir ];
        sqliteDatabases = [ "${dataDir}/mealie.db" ];
      };
    };
}
