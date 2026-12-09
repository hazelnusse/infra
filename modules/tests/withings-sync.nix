{ config, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        withings-sync = pkgs.testers.runNixOSTest {
          name = "withings-sync";
          nodes.machine = {
            imports = [ config.flake.modules.nixos.withings-sync ];
          };
          testScript = ''
            machine.wait_for_unit("withings-sync.timer")
            machine.succeed("runuser -u withings-sync -- withings-sync --help")
            machine.succeed("systemctl list-timers withings-sync.timer | grep -q withings-sync")
            machine.succeed("runuser -u withings-sync -- test -w /var/lib/withings-sync")

            machine.fail("systemctl start withings-sync.service")
            machine.succeed("journalctl -u withings-sync.service | grep -q account.withings.com")
            machine.succeed("test -d /var/lib/withings-sync")
          '';
        };
      };
    };
}
