{ config, ... }:
let
  inherit (config) username;
in
{
  flake.modules.nixos.pc =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      extension = pkgs.gnomeExtensions.tailscale-qs;
    in
    lib.mkIf config.services.tailscale.enable {
      services.tailscale.extraSetFlags = [ "--operator=${username}" ];

      environment.systemPackages = [ extension ];

      programs.dconf.profiles.user.databases = [
        {
          settings."org/gnome/shell" = {
            enabled-extensions = [ extension.extensionUuid ];
            disable-user-extensions = false;
          };
          locks = [ "/org/gnome/shell/disable-user-extensions" ];
        }
      ];
    };
}
