{
  flake.modules.nixos.headscale =
    { config, lib, ... }:
    let
      port = 8085;
      inherit (config.homelab) domain;
    in
    {
      services.headscale = {
        enable = true;
        inherit port;
        settings = {
          server_url = "https://hs.${domain}";
          dns = {
            magic_dns = true;
            base_domain = "tail.${domain}";
            override_local_dns = true;
            nameservers.global = lib.mkDefault [
              "9.9.9.9"
              "1.1.1.1"
            ];
          };
        };
      };

      homelab.services.hs = {
        inherit port;
        public = true;
        description = "Headscale: tailnet coordination";
        backupPaths = [ "/var/lib/headscale" ];
        sqliteDatabases = [ config.services.headscale.settings.database.sqlite.path ];
      };
    };
}
