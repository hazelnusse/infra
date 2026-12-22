{
  flake.modules.nixos.immich =
    { config, ... }:
    let
      port = 2283;
      inherit (config.homelab) domain;
      mediaLocation = "/var/lib/immich";
    in
    {
      services.immich = {
        enable = true;
        host = "127.0.0.1";
        inherit port mediaLocation;
        environment.IMMICH_TRUSTED_PROXIES = "127.0.0.1,::1";
        settings = {
          server.externalDomain = "https://photos.${domain}";
          passwordLogin.enabled = false;
          oauth = {
            enabled = true;
            issuerUrl = "https://id.${domain}";
            autoRegister = true;
            autoLaunch = true;
            buttonText = "Sign in with Pocket ID";
            signingAlgorithm = "ES384";
          };
          backup.database.enabled = false;
          storageTemplate.enabled = true;
          job = {
            thumbnailGeneration.concurrency = 2;
            metadataExtraction.concurrency = 2;
            faceDetection.concurrency = 1;
            smartSearch.concurrency = 1;
            videoConversion.concurrency = 1;
          };
        };
      };

      homelab.services.photos = {
        inherit port;
        description = "Immich: photos and videos";
        backupPaths = [ mediaLocation ];
        backupExclude = map (dir: "${mediaLocation}/${dir}") [
          "thumbs"
          "encoded-video"
          "backups"
        ];
        postgresDatabases = [ "immich" ];
      };
    };
}
