{ config, ... }:
{
  configurations.nixos.librem.module = {
    boot.loader.grub.configurationLimit = 10;

    boot.initrd = {
      availableKernelModules = [ "r8169" ];
      systemd.network.networks."10-wired" = {
        matchConfig.Name = "en*";
        networkConfig.DHCP = "yes";
        dhcpV4Config.ClientIdentifier = "mac";
      };
      network = {
        enable = true;
        ssh = {
          enable = true;
          port = 2222;
          hostKeys = [
            "/etc/secrets/initrd/ssh_host_mldsa44_ed25519_key"
            "/etc/secrets/initrd/ssh_host_ed25519_key"
          ];
          authorizedKeys = config.authorizedKeys;
        };
      };
      clevis = {
        enable = true;
        useTang = true;
        devices.cryptroot.secretFile = "/etc/secrets/initrd/cryptroot.jwe";
      };
      systemd.services.cryptsetup-clevis-cryptroot.preStart = ''
        for _ in $(seq 60); do
          curl -sf --max-time 5 -o /dev/null http://192.168.50.234:7654/adv && exit 0
          sleep 5
        done
        exit 0
      '';
    };
  };
}
