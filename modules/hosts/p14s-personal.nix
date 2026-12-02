{ config, ... }:
{
  configurations.nixos.p14s-personal = {
    module =
      { pkgs, ... }:
      {
        imports = [
          config.flake.modules.nixos.base
          config.flake.modules.nixos.x86-efi
          config.flake.modules.nixos.pc
          config.flake.modules.nixos.laptop-power
        ];

        networking.hostName = "p14s-personal";

        hardware.facter.reportPath = ./p14s-facter.json;

        # nixos-facter would otherwise start dhcpcd on every detected
        # interface alongside NetworkManager; two DHCP clients on one link
        # give duplicate default routes and crash dhcpcd on link teardown.
        hardware.facter.detected.dhcp.enable = false;

        # Host-local rather than in packageSets.pc, because `pc` also feeds
        # the work laptop's workLaptop profile -- and there a Nix-installed Chrome
        # must not shadow the Puppet-provisioned /usr/bin/google-chrome,
        # which is the only build the corporate endpoint security checks
        # recognise (see docs/non-nixos.md). This host has no such
        # constraint, so it keeps getting Chrome from nixpkgs.
        environment.systemPackages = [ pkgs.google-chrome ];

        # Lets this host build aarch64-linux derivations (emulated via
        # qemu-user) so pi4 can be deployed with
        # `nixos-rebuild switch --flake .#pi4 --target-host root@<pi-ip>`
        # from here instead of compiling natively on the Pi's own SD card
        # -- native builds put enough sustained write load on the card to
        # trigger a real MMC-subsystem kernel hang during the pi4 kernel
        # build (see the plan doc's Phase 5 TODO, 2026-08-22).
        boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

        # This value determines the NixOS release from which the default
        # settings for stateful data, like file locations and database versions
        # on your system were taken. It‘s perfectly fine and recommended to leave
        # this value at the release version of the first install of this system.
        # Before changing this value read the documentation for this option
        # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
        system.stateVersion = "26.05"; # Did you read the comment?

        # Below here originally came from /etc/nixos/hardware-configuration.nix
        fileSystems."/" = {
          device = "/dev/mapper/luks-250d5aab-75f6-4fa7-8621-e835482322ea";
          fsType = "ext4";
        };

        boot.initrd.luks.devices."luks-250d5aab-75f6-4fa7-8621-e835482322ea".device =
          "/dev/disk/by-uuid/250d5aab-75f6-4fa7-8621-e835482322ea";

        fileSystems."/boot" = {
          device = "/dev/disk/by-uuid/CE9B-66A8";
          fsType = "vfat";
          options = [
            "fmask=0077"
            "dmask=0077"
          ];
        };

        # Sized above the 86GiB of RAM so a full-memory hibernation
        # image always fits.
        swapDevices = [
          {
            device = "/swapfile";
            size = 98304; # 96 GiB
          }
        ];

        boot.resumeDevice = "/dev/mapper/luks-250d5aab-75f6-4fa7-8621-e835482322ea";

        # Physical offset of /swapfile's first block, from
        # `filefrag -v /swapfile` -- required by the kernel to locate
        # the hibernation image at boot, before any filesystem is
        # mounted. Must be recomputed if the swapfile is ever deleted
        # and recreated.
        boot.kernelParams = [ "resume_offset=166262784" ];

        # The sp5100_tco watchdog register block is present in this
        # laptop's AMD FCH silicon (so the driver binds to it), but that
        # functionality is only board-wired on IPMI-compliant
        # server/workstation boards, not this consumer laptop. Its stop
        # path doesn't work correctly here, hanging every reboot with
        # "watchdog0: watchdog did not stop!" until the hardware watchdog
        # itself eventually fires.
        boot.blacklistedKernelModules = [ "sp5100_tco" ];
      };
    system = "x86_64-linux";
  };
}
