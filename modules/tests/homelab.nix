{ config, ... }:
let
  inherit (config.flake.modules.nixos)
    homelab
    pocket-id
    headscale
    homebox
    actual
    mealie
    ;
in
{
  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        homelab = pkgs.testers.runNixOSTest {
          name = "homelab";
          nodes.server = {
            imports = [
              homelab
              pocket-id
              headscale
              homebox
              actual
              mealie
            ];
            services.homebox.settings.HBOX_OIDC_ENABLED = lib.mkForce "false";
            services.actual.settings.openId.discoveryURL = lib.mkForce "";
            services.mealie.settings.OIDC_AUTH_ENABLED = lib.mkForce false;
            homelab = {
              domain = "example.test";
              lanAddress = "192.168.1.2";
              acme.credentialsFile = pkgs.writeText "acme.env" "CF_DNS_API_TOKEN=dummy";
              services.stub = {
                port = 8080;
                description = "Stub service";
              };
            };
            services.headscale.settings.derp = {
              urls = [ ];
              server = {
                enabled = true;
                region_id = 999;
                stun_listen_addr = "0.0.0.0:3478";
              };
            };
            services.pocket-id.credentials.ENCRYPTION_KEY = pkgs.writeText "key" "0123456789abcdef0123456789abcdef";
            systemd.services.stub = {
              wantedBy = [ "multi-user.target" ];
              script = ''
                mkdir -p /tmp/stub && cd /tmp/stub
                echo stub-ok > index.html
                exec ${lib.getExe pkgs.python3} -m http.server 8080 --bind 127.0.0.1
              '';
            };
            environment.systemPackages = [
              pkgs.curl
              pkgs.sqlite
            ];
          };
          nodes.outside = {
            environment.systemPackages = [ pkgs.curl ];
          };
          testScript =
            { nodes, ... }:
            let
              serverIP = nodes.server.networking.primaryIPAddress;
            in
            ''
              server.wait_for_unit("caddy.service")
              for unit, port in [("stub", 8080), ("pocket-id", 1411), ("headscale", 8085), ("homebox", 7745), ("actual", 5006), ("mealie", 9000)]:
                  server.wait_for_unit(f"{unit}.service")
                  server.wait_for_open_port(port)
              server.wait_for_open_port(443)

              def get(node, host, path="/", address="127.0.0.1"):
                  return node.succeed(
                      f"curl -sfLk --resolve {host}:443:{address} https://{host}{path}"
                  )

              with subtest("trusted clients reach every service"):
                  assert "stub-ok" in get(server, "stub.example.test")
                  index = get(server, "home.example.test")
                  assert "https://stub.example.test" in index, index
                  assert "Stub service" in index, index
                  assert "https://id.example.test" in index, index
                  get(server, "id.example.test")
                  get(server, "hs.example.test", "/health")
                  assert "https://homebox.example.test" in index, index
                  status = get(server, "homebox.example.test", "/api/v1/status")
                  assert '"health":true' in status, status
                  assert "https://actual.example.test" in index, index
                  health = get(server, "actual.example.test", "/health")
                  assert '"status":"UP"' in health, health
                  assert "https://mealie.example.test" in index, index
                  about = get(server, "mealie.example.test", "/api/app/about")
                  assert '"production":true' in about, about

              with subtest("Caddy speaks only TLS 1.3, with the hybrid group first"):
                  url = "--resolve id.example.test:443:127.0.0.1 https://id.example.test/"
                  server.fail(f"curl -sk --tlsv1.2 --tls-max 1.2 {url}")
                  out = server.succeed(f"curl -skv --tlsv1.3 -o /dev/null {url} 2>&1")
                  assert "TLSv1.3" in out, out
                  assert "X25519MLKEM768" in out, out

              with subtest("Mealie refuses password logins"):
                  login = "-d username=changeme@example.com -d password=MyPassword"
                  server.succeed(f"curl -sf {login} http://127.0.0.1:9000/api/auth/token")
                  code = server.succeed(
                      "curl -sk -o /dev/null -w '%{http_code}'"
                      f" --resolve mealie.example.test:443:127.0.0.1 {login}"
                      " https://mealie.example.test/api/auth/token"
                  )
                  assert code == "403", code

              with subtest("outside clients reach only public services"):
                  outside.wait_until_succeeds("ping -c1 ${serverIP}")
                  get(outside, "id.example.test", address="${serverIP}")
                  get(outside, "hs.example.test", "/health", address="${serverIP}")
                  for host in ["stub.example.test", "home.example.test"]:
                      status, _ = outside.execute(
                          f"curl -sk --resolve {host}:443:${serverIP} https://{host}/"
                      )
                      assert status in (52, 56, 92), f"{host}: curl exited {status}"

              with subtest("SQLite databases are copied consistently"):
                  for group in ["a", "b"]:
                      server.succeed(
                          f"sqlite3 /var/lib/private/actual/user-files/group-{group}.sqlite"
                          " 'CREATE TABLE messages (x)'"
                      )
                  server.succeed("""${nodes.server.homelab.backupPrepareCommand}""")
                  for db in [
                      "id-pocket-id.db",
                      "hs-db.sqlite",
                      "homebox-homebox.db",
                      "actual-account.sqlite",
                      "actual-group-a.sqlite",
                      "actual-group-b.sqlite",
                      "mealie-mealie.db",
                  ]:
                      result = server.succeed(
                          f"sqlite3 /var/backup/sqlite/{db} 'PRAGMA integrity_check'"
                      )
                      assert result.strip() == "ok", f"{db}: {result}"
            '';
        };
      };
    };
}
