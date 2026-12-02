{
  perSystem =
    { pkgs, ... }:
    {
      # Builds from the local checkout (like `update` does for every other
      # host) and deploys to pi4 over SSH -- run from p14s-personal, which
      # has boot.binfmt.emulatedSystems set up to build aarch64-linux. An
      # optional second argument builds straight from a GitHub ref instead,
      # so a PR can be tried on pi4 without touching this checkout. The
      # build's out-link is a GC root, so this host's nix-gc doesn't throw
      # away the emulated build and force a full rebuild next deploy.
      # --no-reexec because nixos-rebuild still re-execs with --store-path
      # and, lacking --flake, looks itself up via <nixpkgs/nixos>. A GitHub
      # ref is fetched with --refresh: Nix otherwise reuses the commit it
      # resolved for that ref for up to tarball-ttl (an hour by default).
      packages.deploy-pi4 = pkgs.writeShellApplication {
        name = "deploy-pi4";
        runtimeInputs = [ pkgs.nixos-rebuild ];
        text = ''
          target="''${1:-root@192.168.50.234}"
          flake="$HOME/repos/infra"
          refresh=()
          if [ -n "''${2:-}" ]; then
            flake="github:hazelnusse/infra/$2"
            refresh=(--refresh)
          fi
          gcroot="''${XDG_STATE_HOME:-$HOME/.local/state}/deploy-pi4/system"
          mkdir -p "$(dirname "$gcroot")"
          nix build "$flake#nixosConfigurations.pi4.config.system.build.toplevel" \
            --out-link "$gcroot" "''${refresh[@]}"
          nixos-rebuild switch --no-reexec \
            --store-path "$(readlink -f "$gcroot")" \
            --target-host "$target"
        '';
      };
    };
}
