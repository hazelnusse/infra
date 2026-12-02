{ withSystem, ... }:
{
  perSystem =
    { config, pkgs, ... }:
    {
      packages.gh-stack = pkgs.runCommand "gh-stack-${pkgs.gh-stack.version}" { } ''
        mkdir -p $out/bin
        ln -s ${pkgs.gh-stack}/bin/gh-stack $out/bin/gh-stack
      '';

      packageSets.pc = [ config.packages.gh-stack ];
    };

  flake.modules.nixos.pc =
    { pkgs, ... }:
    let
      ghStack = withSystem pkgs.stdenv.hostPlatform.system (psArgs: psArgs.config.packages.gh-stack);
    in
    {
      systemd.user.tmpfiles.rules = [
        "L+ %h/.local/share/gh/extensions/gh-stack - - - - ${ghStack}/bin"
      ];
    };
}
