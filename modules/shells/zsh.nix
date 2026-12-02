top@{ moduleWithSystem, ... }:
{
  flake.modules.nixos.pc = moduleWithSystem (
    { config }:
    {
      # Point programs.zsh at the wrapped package too, not just the login
      # shell -- otherwise this module's own environment.systemPackages
      # entry (plain pkgs.zsh) collides with the wrapped one, and which
      # one wins /run/current-system/sw/bin/zsh depends on accidental
      # systemPackages list ordering, not anything deterministic.
      programs.zsh = {
        enable = true;
        package = config.packages.zsh;
      };
      users.users.${top.config.username}.shell = config.packages.zsh;
    }
  );
}
