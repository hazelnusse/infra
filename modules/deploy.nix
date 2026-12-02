{ config, lib, ... }:
{
  options.deploy = lib.mkOption {
    default = { };
    description = ''
      Hosts deployed over SSH from another machine. Each entry becomes a
      `deploy-<host> [target] [github-ref]` package (and zsh function)
      that builds the host's system from this checkout, or from the
      given GitHub ref, and switches the target to it.
    '';
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          target = lib.mkOption {
            type = lib.types.str;
            description = "Default SSH destination, overridable by the first argument.";
          };
          sudo = lib.mkEnableOption "elevating with sudo, prompting for its password, for a non-root SSH user";
          useSubstitutes = lib.mkEnableOption "the target fetching missing paths from binary caches itself";
          gcRoot = lib.mkEnableOption ''
            building into a GC root under $XDG_STATE_HOME first and deploying
            that store path, so an expensive build survives this machine's
            garbage collection
          '';
        };
      }
    );
  };

  config.perSystem =
    { pkgs, ... }:
    {
      packages = lib.mapAttrs' (
        host: cfg:
        let
          flags = lib.concatMapStrings (f: " ${f}") (
            lib.optionals cfg.sudo [
              "--elevate=sudo"
              "--ask-elevate-password"
            ]
            ++ lib.optional cfg.useSubstitutes "--use-substitutes"
          );
        in
        lib.nameValuePair "deploy-${host}" (
          pkgs.writeShellApplication {
            name = "deploy-${host}";
            runtimeInputs = [ pkgs.nixos-rebuild ];
            text = ''
              # --refresh: Nix otherwise reuses the commit it resolved for
              # a GitHub ref for up to tarball-ttl (an hour by default).
              target="''${1:-${cfg.target}}"
              flake="$HOME/repos/infra"
              refresh=()
              if [ -n "''${2:-}" ]; then
                flake="github:hazelnusse/infra/$2"
                refresh=(--refresh)
              fi
            ''
            + (
              if cfg.gcRoot then
                ''
                  gcroot="''${XDG_STATE_HOME:-$HOME/.local/state}/deploy-${host}/system"
                  mkdir -p "$(dirname "$gcroot")"
                  nix build "$flake#nixosConfigurations.${host}.config.system.build.toplevel" \
                    --out-link "$gcroot" "''${refresh[@]}"
                  # --no-reexec: with --store-path and no --flake,
                  # nixos-rebuild would re-exec itself via <nixpkgs/nixos>.
                  nixos-rebuild switch --no-reexec \
                    --store-path "$(readlink -f "$gcroot")" \
                    --target-host "$target"${flags}
                ''
              else
                ''
                  nixos-rebuild switch --flake "$flake#${host}" --target-host "$target" \
                   ${flags} "''${refresh[@]}"
                ''
            );
          }
        )
      ) config.deploy;
    };
}
