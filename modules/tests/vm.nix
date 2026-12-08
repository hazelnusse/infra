{ config, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        vm-smoke-test = pkgs.testers.runNixOSTest {
          name = "vm-smoke-test";
          nodes.machine = { };
          testScript = ''
            machine.wait_for_unit("multi-user.target")
            machine.succeed("echo ok")
          '';
        };
        base-x86-efi-pc-boot = pkgs.testers.runNixOSTest {
          name = "base-x86-efi-pc-boot";
          nodes.machine = {
            imports = [
              config.flake.modules.nixos.workstation
            ];
            system.stateVersion = "26.05";
          };
          testScript = ''
            machine.wait_for_unit("multi-user.target")
            machine.wait_for_unit("sshd.service")
            machine.succeed("systemctl is-system-running --wait")
          '';
        };
        base-server-boot = pkgs.testers.runNixOSTest {
          name = "base-server-boot";
          nodes.machine = {
            imports = [
              config.flake.modules.nixos.base
              config.flake.modules.nixos.server
            ];
            system.stateVersion = "26.11";
          };
          testScript = ''
            machine.wait_for_unit("multi-user.target")
            machine.wait_for_unit("sshd.service")
            machine.succeed("systemctl is-system-running --wait")
            machine.succeed("timedatectl show -p Timezone --value | grep -qx America/Los_Angeles")
          '';
        };
      };
    };
}
