{
  flake.modules.nixos.paperless =
    { config, ... }:
    let
      port = 28981;
      inherit (config.homelab) domain;
      dataDir = "/var/lib/paperless";
    in
    {
      services.paperless = {
        enable = true;
        address = "127.0.0.1";
        inherit port dataDir;
        domain = "paperless.${domain}";
        database.createLocally = true;
        tesseractLanguages = null;
        settings = {
          PAPERLESS_OCR_LANGUAGE = "eng";
          PAPERLESS_AI_ENABLED = false;
          PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
          PAPERLESS_ACCOUNT_ALLOW_SIGNUPS = false;
          PAPERLESS_SOCIAL_AUTO_SIGNUP = true;
          PAPERLESS_DISABLE_REGULAR_LOGIN = true;
          PAPERLESS_REDIRECT_LOGIN_TO_SSO = true;
          PAPERLESS_SOCIAL_ACCOUNT_SYNC_GROUPS = true;
          PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = "admins";
        };
      };

      services.caddy.virtualHosts."paperless.${domain}".extraConfig = ''
        @djangoAdmin path /admin /admin/*
        respond @djangoAdmin 403
      '';

      homelab.services.paperless = {
        inherit port;
        description = "Paperless-ngx: scanned documents";
        backupPaths = [ dataDir ];
        backupExclude = [ "${dataDir}/index" ];
        postgresDatabases = [ "paperless" ];
      };
    };
}
