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
          hostKeys = [ "/etc/secrets/initrd/ssh_host_ed25519_key" ];
          authorizedKeys = config.authorizedKeys;
        };
      };
    };
  };
}
