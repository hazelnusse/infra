{ config, ... }:
let
  inherit (config.flake.modules.nixos)
    homelab
    pocket-id
    headscale
    homebox
    actual
    mealie
    paperless
    immich
    ;
in
{
  perSystem =
    { lib, pkgs, ... }:
    let
      testPdf =
        pkgs.runCommand "paperless-test.pdf"
          {
            nativeBuildInputs = [
              pkgs.enscript
              pkgs.ghostscript
            ];
          }
          ''
            echo "homelab paperless quokka" | enscript -B -o - | ps2pdf - $out
          '';
      testJpeg = pkgs.runCommand "immich-test.jpg" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
        magick -size 16x16 xc:red $out
      '';
    in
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
              paperless
              immich
            ];
            virtualisation.memorySize = 4096;
            services.homebox.settings.HBOX_OIDC_ENABLED = lib.mkForce "false";
            services.actual.settings.openId.discoveryURL = lib.mkForce "";
            services.mealie.settings.OIDC_AUTH_ENABLED = lib.mkForce false;
            services.paperless = {
              passwordFile = pkgs.writeText "paperless-admin" "test-only-password";
              settings.PAPERLESS_APPS = lib.mkForce "";
            };
            services.immich = {
              machine-learning.enable = false;
              settings.passwordLogin.enabled = lib.mkForce true;
              settings.oauth.enabled = lib.mkForce false;
            };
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
              pkgs.jq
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
              for unit, port in [("stub", 8080), ("pocket-id", 1411), ("headscale", 8085), ("homebox", 7745), ("actual", 5006), ("mealie", 9000), ("paperless-web", 28981), ("immich-server", 2283)]:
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
                  assert "https://paperless.example.test" in index, index
                  get(server, "paperless.example.test", "/accounts/login/")
                  assert "https://photos.example.test" in index, index
                  ping = get(server, "photos.example.test", "/api/server/ping")
                  assert "pong" in ping, ping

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

              with subtest("Paperless blocks Django admin and consumes an upload"):
                  for path in ["/admin", "/admin/login/"]:
                      code = server.succeed(
                          "curl -sk -o /dev/null -w '%{http_code}'"
                          " --resolve paperless.example.test:443:127.0.0.1"
                          f" https://paperless.example.test{path}"
                      )
                      assert code == "403", f"{path}: {code}"
                  api = (
                      "curl -sfk -u admin:test-only-password"
                      " --resolve paperless.example.test:443:127.0.0.1"
                      " https://paperless.example.test/api"
                  )
                  server.wait_until_succeeds(f"{api}/documents/", timeout=300)
                  server.succeed(f"{api}/documents/post_document/ -F document=@${testPdf}")
                  server.wait_until_succeeds(
                      f"{api}/documents/?query=quokka | grep -q '\"count\":1'", timeout=600
                  )

              with subtest("Immich takes an upload"):
                  api = "curl -sfk --resolve photos.example.test:443:127.0.0.1 https://photos.example.test/api"
                  json = "-H 'Content-Type: application/json'"
                  creds = '"email": "admin@example.test", "password": "test-only-password"'
                  server.succeed(
                      f"{api}/auth/admin-sign-up {json}"
                      f""" -d '{{{creds}, "name": "Admin"}}'"""
                  )
                  token = server.succeed(
                      f"{api}/auth/login {json} -d '{{{creds}}}' | jq -r .accessToken"
                  ).strip()
                  server.succeed(
                      f"{api}/assets -H 'Authorization: Bearer {token}'"
                      " -F assetData=@${testJpeg}"
                      " -F fileCreatedAt=2026-01-01T00:00:00Z"
                      " -F fileModifiedAt=2026-01-01T00:00:00Z"
                  )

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

              with subtest("PostgreSQL databases are dumped"):
                  listing = server.succeed(
                      "pg_restore --list /var/backup/postgres/paperless-paperless.dump"
                  )
                  assert "TABLE DATA public documents_document" in listing, listing
                  listing = server.succeed(
                      "pg_restore --list /var/backup/postgres/photos-immich.dump"
                  )
                  assert "TABLE DATA public asset " in listing, listing
            '';
        };
      };
    };
}
