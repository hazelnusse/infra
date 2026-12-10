{
  flake.modules.nixos.homebox =
    { config, ... }:
    let
      port = 7745;
      inherit (config.homelab) domain;
    in
    {
      services.homebox = {
        enable = true;
        settings = {
          HBOX_WEB_HOST = "127.0.0.1";
          HBOX_WEB_PORT = toString port;
          HBOX_OPTIONS_HOSTNAME = "homebox.${domain}";
          HBOX_OPTIONS_TRUST_PROXY = "true";
          HBOX_OPTIONS_ALLOW_LOCAL_LOGIN = "false";
          HBOX_OIDC_ENABLED = "true";
          HBOX_OIDC_ISSUER_URL = "https://id.${domain}";
          HBOX_OIDC_SCOPE = "openid profile email groups";
          HBOX_OIDC_ALLOWED_GROUPS = "admins,family";
          HBOX_OIDC_BUTTON_TEXT = "Sign in with Pocket ID";
          HBOX_OIDC_AUTO_REDIRECT = "true";
        };
      };

      homelab.services.homebox = {
        inherit port;
        description = "Homebox: home inventory";
        backupPaths = [ "/var/lib/homebox" ];
        sqliteDatabases = [ "/var/lib/homebox/data/homebox.db" ];
      };
    };
}
