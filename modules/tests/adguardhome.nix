{ config, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    let
      password = "test-password";
      passwordHash = pkgs.writeText "admin-password-hash" "$2y$10$XSJFYp559AJ8LEeq9g/ej.89ZH5JBWHMgMCh0eLxxxZR3eLKHd9KW";
      blocklist = pkgs.writeText "blocklist" ''
        0.0.0.0 doubleclick.net
        0.0.0.0 aic-common.lgthinq.com
      '';
    in
    {
      checks.adguardhome-dns = pkgs.testers.runNixOSTest {
        name = "adguardhome-dns";
        containers.machine =
          { pkgs, ... }:
          {
            imports = [
              config.flake.modules.nixos.base
              config.flake.modules.nixos.adguardhome
            ];
            system.stateVersion = "26.05";
            environment.systemPackages = [
              pkgs.dig
              pkgs.curl
            ];
            services.adguardhome.settings = {
              filters = lib.mkForce [
                {
                  id = 1;
                  enabled = true;
                  name = "test list";
                  url = "${blocklist}";
                }
              ];
              filtering = {
                safe_fs_patterns = [ "/nix/store/*" ];
                rewrites = [
                  {
                    domain = "home.example.com";
                    answer = "192.0.2.42";
                    enabled = true;
                  }
                ];
              };
            };
            systemd.services.adguardhome.serviceConfig.LoadCredential = [
              "admin-password-hash:${passwordHash}"
            ];
          };
        testScript = ''
          import json

          machine.wait_for_unit("adguardhome.service")
          machine.wait_for_open_port(53)
          machine.wait_for_open_port(80)

          def dig(name):
              return machine.succeed(f"dig @127.0.0.1 +short +time=2 +tries=1 {name} || true").strip()

          with subtest("listed domain is blocked"):
              machine.wait_until_succeeds("test \"$(dig @127.0.0.1 +short doubleclick.net)\" = 0.0.0.0", timeout=60)

          with subtest("allowlist overrides the list"):
              assert dig("aic-common.lgthinq.com") != "0.0.0.0"

          with subtest("rewrite answers locally"):
              assert dig("home.example.com") == "192.0.2.42"

          with subtest("admin login needs the right password"):
              def login(pw):
                  body = json.dumps({"name": "admin", "password": pw})
                  return machine.succeed(
                      f"curl -s -o /dev/null -w '%{{http_code}}' -H 'Content-Type: application/json' "
                      f"-d '{body}' http://127.0.0.1/control/login"
                  )
              assert login("wrong") != "200"
              assert login("${password}") == "200"
              machine.fail("grep -q ADMIN_PASSWORD_HASH /var/lib/AdGuardHome/AdGuardHome.yaml")
        '';
      };
    };
}
