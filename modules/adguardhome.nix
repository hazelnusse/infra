{
  flake.modules.nixos.adguardhome =
    { lib, ... }:
    {
      services.adguardhome = {
        enable = true;
        mutableSettings = false;
        settings = {
          http.address = "0.0.0.0:80";
          users = [
            {
              name = "admin";
              password = "@ADMIN_PASSWORD_HASH@";
            }
          ];
          dns = {
            bind_hosts = [ "0.0.0.0" ];
            port = 53;
            upstream_dns = [
              "https://dns.quad9.net/dns-query"
              "https://cloudflare-dns.com/dns-query"
            ];
            bootstrap_dns = [
              "9.9.9.9"
              "1.1.1.1"
            ];
          };
          querylog = {
            enabled = true;
            file_enabled = true;
            interval = "24h";
          };
          statistics = {
            enabled = true;
            interval = "168h";
          };
          filters = [
            {
              id = 1;
              enabled = true;
              name = "Steven Black's unified hosts";
              url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
            }
            {
              id = 2;
              enabled = true;
              name = "AdGuard DNS filter";
              url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
            }
            {
              id = 3;
              enabled = true;
              name = "HaGeZi's Pro Blocklist";
              url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_48.txt";
            }
          ];
          user_rules = [
            "@@||aic-common.lgthinq.com^"
            "@@||common.iot.aic.lgthinq.com^"
          ];
          filtering = {
            protection_enabled = true;
            filtering_enabled = true;
            rewrites_enabled = true;
          };
        };
      };

      systemd.services.adguardhome = {
        preStart = lib.mkAfter ''
          config="$STATE_DIRECTORY/AdGuardHome.yaml"
          hash="$(< "$CREDENTIALS_DIRECTORY/admin-password-hash")"
          contents="$(< "$config")"
          printf '%s\n' "''${contents//@ADMIN_PASSWORD_HASH@/$hash}" > "$config"
        '';
      };

    };
}
