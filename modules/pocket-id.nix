{
  flake.modules.nixos.pocket-id =
    { config, ... }:
    let
      port = 1411;
      dataDir = config.services.pocket-id.dataDir;
    in
    {
      services.pocket-id = {
        enable = true;
        settings = {
          PORT = port;
          HOST = "127.0.0.1";
          APP_URL = "https://id.${config.homelab.domain}";
          TRUST_PROXY = true;
          ANALYTICS_DISABLED = true;
          VERSION_CHECK_DISABLED = true;
        };
      };

      homelab.services.id = {
        inherit port;
        public = true;
        description = "Pocket ID: accounts and sign-in";
        backupPaths = [ dataDir ];
        sqliteDatabases = [ "${dataDir}/data/pocket-id.db" ];
      };
    };
}
