{ config, inputs, ... }:
{
  configurations.nixos.librem = {
    module = {
      imports = [
        config.flake.modules.nixos.base
        config.flake.modules.nixos.server
        inputs.disko.nixosModules.disko
        inputs.nixos-hardware.nixosModules.common-cpu-intel
        inputs.nixos-hardware.nixosModules.common-pc-ssd
      ];

      networking.hostName = "librem";

      services.smartd.enable = true;

      networking.dhcpcd.extraConfig = "clientid";

      users.users.root.openssh.authorizedKeys.keys = config.authorizedKeys;

      system.stateVersion = "26.11";

      hardware.facter.reportPath = ./librem-facter.json;

      hardware.intelgpu = {
        computeRuntime = "legacy";
        vaapiDriver = "intel-media-driver";
      };
      boot.kernelParams = [ "i915.enable_guc=2" ];
    };
    system = "x86_64-linux";
  };
}
