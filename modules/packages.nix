{
  lib,
  flake-parts-lib,
  moduleWithSystem,
  ...
}:
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { lib, ... }:
    {
      options.packageSets = {
        base = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Packages installed on every host, including headless ones.";
        };
        pc = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Additional packages installed on desktop/GUI hosts.";
        };
        workLaptop = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
          description = "Complete contents of the non-NixOS workLaptop profile; nothing is inherited from base or pc.";
        };
      };
    }
  );

  config = {
    perSystem =
      { config, pkgs, ... }:
      {
        nixpkgs.config.allowUnfreePackages = [
          "claude-code"
          # Only reached via p14s-personal's own systemPackages. Still
          # needed here because every nixosConfiguration reuses this
          # perSystem `pkgs` (modules/nixpkgs.nix), rather than
          # instantiating its own.
          "google-chrome"
        ];

        packageSets =
          let
            portableBase = with pkgs; [
              config.packages.tmux
              curl
              fd
              htop
              ripgrep
              tree
              unzip
              usbutils
            ];
            portablePc = with pkgs; [
              config.packages.git
              config.packages.nixvim
              config.packages.starship
              bazelisk
              clang
              claude-code
              claude-monitor
              difftastic
              dmidecode
              eza
              firefox
              gh
              gnome-tweaks
              gnumake
              nerd-fonts.jetbrains-mono
              noto-fonts-color-emoji
              noto-fonts-monochrome-emoji
              pinta
              sops
              ssh-to-age
              wget
              xclip
            ];
          in
          {
            base = portableBase ++ [ config.packages.ssh ];
            pc = portablePc ++ [
              config.packages.alacritty
              config.packages.zsh
              pkgs.ledger-live-desktop
              pkgs.telegram-desktop
            ];
            workLaptop =
              portableBase
              ++ portablePc
              ++ (with pkgs; [
                config.packages.alacritty-nixgl
                config.packages.zsh-work
                awscli2
                azure-cli
                jira-cli-go
                wireguard-tools
              ]);
          };
      };

    flake.modules.nixos = {
      base = moduleWithSystem (
        { config }:
        {
          environment.systemPackages = config.packageSets.base;
        }
      );
      pc = moduleWithSystem (
        { config }:
        {
          environment.systemPackages = config.packageSets.pc;
        }
      );
    };
  };
}
