{
  flake.modules.nixos.actual =
    { config, ... }:
    let
      port = 5006;
      inherit (config.homelab) domain;
      dataDir = "/var/lib/private/actual";
    in
    {
      services.actual = {
        enable = true;
        settings = {
          hostname = "127.0.0.1";
          inherit port;
          trustedProxies = [
            "127.0.0.1/32"
            "::1/128"
          ];
          loginMethod = "openid";
          allowedLoginMethods = [ "openid" ];
          enforceOpenId = true;
          userCreationMode = "login";
          openId = {
            discoveryURL = "https://id.${domain}/.well-known/openid-configuration";
            server_hostname = "https://actual.${domain}";
            issuer.name = "Pocket ID";
          };
        };
      };

      homelab.services.actual = {
        inherit port;
        description = "Actual: budgeting";
        backupPaths = [ dataDir ];
        sqliteDatabases = [
          "${dataDir}/server-files/account.sqlite"
          "${dataDir}/user-files/group-*.sqlite"
        ];
      };
    };
}
