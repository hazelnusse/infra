{ config, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        homelab = pkgs.testers.runNixOSTest {
          name = "homelab";
          nodes.machine = {
            imports = [ config.flake.modules.nixos.homelab ];
            homelab = {
              domain = "example.test";
              lanAddress = "127.0.0.1";
              acme.credentialsFile = pkgs.writeText "acme.env" "CF_DNS_API_TOKEN=dummy";
              services.stub = {
                port = 8080;
                description = "Stub service";
              };
            };
            systemd.services.stub = {
              wantedBy = [ "multi-user.target" ];
              script = ''
                mkdir -p /tmp/stub && cd /tmp/stub
                echo stub-ok > index.html
                exec ${lib.getExe pkgs.python3} -m http.server 8080 --bind 127.0.0.1
              '';
            };
            environment.systemPackages = [ pkgs.curl ];
          };
          testScript = ''
            machine.wait_for_unit("caddy.service")
            machine.wait_for_unit("stub.service")
            machine.wait_for_open_port(443)
            machine.wait_for_open_port(8080)

            def get(host):
                return machine.succeed(
                    f"curl -sfk --resolve {host}:443:127.0.0.1 https://{host}/"
                )

            assert "stub-ok" in get("stub.example.test")
            index = get("home.example.test")
            assert "https://stub.example.test" in index, index
            assert "Stub service" in index, index
          '';
        };
      };
    };
}
