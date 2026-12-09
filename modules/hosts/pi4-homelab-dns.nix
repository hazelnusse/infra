{ config, ... }:
let
  librem = config.flake.nixosConfigurations.librem.config.homelab;
in
{
  configurations.nixos.pi4.module = {
    services.pihole-ftl.settings.dns.hosts = map (
      name: "${librem.lanAddress} ${name}"
    ) librem.hostNames;
  };
}
