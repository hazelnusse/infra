{ config, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        tang-clevis = pkgs.testers.runNixOSTest {
          name = "tang-clevis";
          nodes.tang = {
            imports = [ config.flake.modules.nixos.tang ];
            virtualisation.vlans = [ 50 ];
            environment.systemPackages = [ pkgs.curl ];
          };
          nodes.client = {
            virtualisation.vlans = [ 50 ];
            environment.systemPackages = [
              pkgs.clevis
              pkgs.curl
            ];
          };
          testScript = ''
            start_all()
            tang.wait_for_unit("tangd.socket")
            client.wait_for_unit("multi-user.target")

            url = "http://tang:7654"
            client.wait_until_succeeds(f"curl -sf {url}/adv")
            client.succeed(
              f"echo -n secret | clevis encrypt tang '{{\"url\": \"{url}\"}}' -y > /tmp/s.jwe"
            )
            out = client.succeed("clevis decrypt < /tmp/s.jwe")
            assert out == "secret", f"unexpected decrypt output: {out!r}"

            tang.fail("curl -sf --max-time 5 http://127.0.0.1:7654/adv")
          '';
        };
      };
    };
}
