{
  flake.modules.nixos.base =
    { config, ... }:
    {
      nix.gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 14d";
      };

      systemd.services.nix-gc.preStart = ''
        ${config.nix.package}/bin/nix-env -p /nix/var/nix/profiles/system \
          --delete-generations +10
      '';
    };
}
