{ config, ... }:
{
  # NixOS has no FHS (/bin/bash, standard dynamic linker paths), which
  # trips up prebuilt non-Nix-patched binaries -- notably the bazel
  # release bazelisk downloads at runtime (see modules/packages.nix and
  # modules/renovate.nix). Not needed in the non-NixOS workLaptop profile:
  # a normal Linux distro already has a real FHS, so this problem doesn't
  # exist there.
  flake.modules.nixos.nix-ld =
    { pkgs, ... }:
    {
      programs.nix-ld.enable = true;
      programs.nix-ld.libraries = with pkgs; [
        stdenv.cc.cc
        openssl
        zlib
      ];
    };

  flake.modules.nixos.pc.imports = [ config.flake.modules.nixos.nix-ld ];
}
