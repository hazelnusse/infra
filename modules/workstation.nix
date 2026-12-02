{ config, ... }:
{
  flake.modules.nixos.workstation.imports = with config.flake.modules.nixos; [
    base
    x86-efi
    pc
  ];
}
