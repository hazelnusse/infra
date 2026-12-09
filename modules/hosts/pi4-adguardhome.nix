{ config, ... }:
let
  librem = config.flake.nixosConfigurations.librem.config.homelab;
in
{
  configurations.nixos.pi4.module =
    { config, ... }:
    let
      dnsPorts = {
        allowedTCPPorts = [
          53
          80
        ];
        allowedUDPPorts = [ 53 ];
      };
    in
    {
      services.adguardhome.settings.filtering.rewrites = map (name: {
        domain = name;
        answer = librem.lanAddress;
        enabled = true;
      }) librem.privateHostNames;

      sops.secrets.adguard-admin-password-hash = { };
      systemd.services.adguardhome.serviceConfig.LoadCredential = [
        "admin-password-hash:${config.sops.secrets.adguard-admin-password-hash.path}"
      ];

      networking.firewall.interfaces = {
        end0 = dnsPorts;
        tailscale0 = dnsPorts;
        wg0 = dnsPorts;
      };
    };
}
