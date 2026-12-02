{ config, ... }:
{
  flake.modules.nixos.pc = {
    # TODO: look up Dawn's awesome sauce for networking
    networking.networkmanager.enable = true;
    users.users.${config.username}.extraGroups = [ "networkmanager" ];

    # nixos-facter would otherwise start dhcpcd on every detected
    # interface alongside NetworkManager; two DHCP clients on one link
    # give duplicate default routes and crash dhcpcd on link teardown.
    hardware.facter.detected.dhcp.enable = false;
  };
}
