{
  flake.modules.nixos.tang = {
    services.tang = {
      enable = true;
      ipAddressAllow = [ "192.168.50.0/24" ];
    };
    networking.firewall.allowedTCPPorts = [ 7654 ];
  };
}
