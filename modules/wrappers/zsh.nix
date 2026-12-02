let
  common =
    { pkgs, lib, ... }:
    let
      # Pinned directly from bazel's own source rather than depending on
      # pkgs.bazel: we use bazelisk instead (see modules/packages.nix and
      # modules/nix-ld.nix -- nixpkgs' plain `bazel` is a stale 7.x while
      # bazelisk fetches whatever a project's .bazelversion actually
      # pins), and pulling in the full bazel closure just for this one
      # completion file would bloat every host's shared zsh wrapper,
      # including headless ones that never run bazel at all.
      bazelZshCompletion = pkgs.runCommand "bazel-zsh-completion" { } ''
        mkdir -p $out/share/zsh/site-functions
        cp ${
          pkgs.fetchurl {
            url = "https://raw.githubusercontent.com/bazelbuild/bazel/9.2.0/scripts/zsh_completion/_bazel";
            hash = "sha256-QJTchK3S8jgjvDQRhq32uEh/vV1BZL1S2YiRxBUR66Q=";
          }
        } $out/share/zsh/site-functions/_bazel
      '';
    in
    {
      zshAliases = {
        t = "tree";
        v = "nvim";
        # xclip defaults to the PRIMARY X11 selection (populated just by
        # highlighting text), not CLIPBOARD (populated by an explicit
        # copy action, e.g. Ctrl+C) -- this makes plain `xclip` match
        # what most apps' copy/paste actually mean. `\xclip` still gives
        # the raw default if ever needed.
        xclip = "xclip -selection clipboard";

        ls = "eza --icons --group-directories-first";
        l = "eza --icons --group-directories-first";
        ll = "eza -lh --icons --group-directories-first";
        la = "eza -la --icons --group-directories-first";
        lt = "eza --tree --level=2 --icons --group-directories-first";
        lg = "eza -l --git --icons --group-directories-first";
        ld = "eza --only-dirs --icons";
        lf = "eza --only-files --icons";
        lr = "eza --recurse --all --icons";
        lS = "eza --oneline --icons";
        lx = "eza -la --group-directories-first --extended --icons";
        lh = "eza --hyperlink --all --icons";
        lsize = "eza -l --sort=size --icons";
        lmod = "eza -l --sort=modified --icons";
        lignore = "eza --git-ignore --icons";
      };

      env = {
        EDITOR = "nvim";
        BROWSER = lib.mkDefault "firefox";
        COLORTERM = "truecolor";
        # The upstream completion script's dynamic completions (command
        # list, flags, info keys) shell out to $BAZEL, defaulting to the
        # literal name "bazel" -- we only install bazelisk, so without
        # this override those invocations fail silently and produce no
        # completions, even though compdef correctly binds the widget.
        BAZEL = "bazelisk";
        # Cursor-shape escape codes render as visible garbage through
        # tmux+alacritty; vi-mode keybindings are unaffected by this.
        ZVM_CURSOR_STYLE_ENABLED = "false";
      };

      zshrc.content = ''
        HISTFILE="$HOME/.zsh_history"
        HISTSIZE=50000
        SAVEHIST=50000
        setopt APPEND_HISTORY
        setopt SHARE_HISTORY
        setopt EXTENDED_HISTORY
        setopt HIST_IGNORE_ALL_DUPS
        setopt HIST_IGNORE_SPACE
        setopt HIST_REDUCE_BLANKS

        # Generic completion directories, scanned in addition to whatever's
        # baked into the wrapper below -- covers the NixOS system profile
        # and the non-NixOS `nix profile` workLaptop entry, so any
        # package that ships its own completions (not just bazel) gets
        # picked up automatically. Missing directories are silently
        # skipped by zsh.
        fpath=(
          ${bazelZshCompletion}/share/zsh/site-functions
          /run/current-system/sw/share/zsh/site-functions
          ~/.nix-profile/share/zsh/site-functions
          $fpath
        )

        autoload -Uz compinit
        compinit

        # The upstream script only declares "#compdef bazel", but the
        # binary we actually install is bazelisk (see modules/packages.nix)
        # -- bind its completion explicitly rather than relying on zsh's
        # inconsistent automatic alias-completion resolution.
        compdef _bazel bazelisk

        source ${pkgs.zsh-vi-mode}/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh
        source ${pkgs.zsh-autosuggestions}/share/zsh-autosuggestions/zsh-autosuggestions.zsh
        source ${pkgs.zsh-syntax-highlighting}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

        eval "$(starship init zsh)"

        # NixOS hosts rebuild the system; everywhere else (the work
        # laptop) replaces the workLaptop entry in the user's Nix profile.
        # An optional argument builds straight from a GitHub ref (a
        # branch, tag, or commit) instead of this checkout, so a PR can be
        # tried before merging without touching this repo's working tree
        # -- `update` with no argument reverts to whatever's checked out
        # here, or to GitHub's main on hosts without a checkout (always,
        # for the work laptop).
        #
        # The entry is removed and re-added rather than upgraded in place:
        # `nix profile upgrade` keeps following whatever ref the entry was
        # first installed from, and adding a second entry for a new ref
        # collides with the first on every file. Building first means a
        # broken ref leaves the existing entry untouched.
        #
        # GitHub refs are fetched with --refresh: Nix otherwise reuses the
        # commit it resolved for a ref for up to tarball-ttl (an hour by
        # default), so a just-merged change could be silently skipped.
        update() {
          if [ -f /etc/NIXOS ]; then
            local flake="$HOME/repos/infra"
            local -a refresh=()
            if [ -n "''${1:-}" ]; then
              flake="github:hazelnusse/infra/$1"
            elif [ ! -f "$flake/flake.nix" ]; then
              flake="github:hazelnusse/infra/main"
            fi
            [[ $flake == github:* ]] && refresh=(--refresh)
            sudo nixos-rebuild switch --flake "$flake" "''${refresh[@]}"
          else
            local installable="github:hazelnusse/infra/''${1:-main}#workLaptop"
            nix build "$installable" --no-link --refresh \
              && nix profile remove workLaptop \
              && nix profile add "$installable"
          fi
        }

        # Thin wrappers around the deploy-pi4/deploy-nuc packages
        # (modules/hosts/pi4-deploy.nix, modules/hosts/nuc-deploy.nix),
        # which build a host's system from this repo (or, given a second
        # argument, straight from a GitHub ref) and deploy it over SSH.
        deploy-pi4() {
          nix run "$HOME/repos/infra#deploy-pi4" -- "$@"
        }
        deploy-nuc() {
          nix run "$HOME/repos/infra#deploy-nuc" -- "$@"
        }
      '';
    };
in
{
  flake.wrappers.zsh =
    { wlib, ... }:
    {
      imports = [
        wlib.wrapperModules.zsh
        common
      ];
    };

  flake.wrappers.zsh-work =
    { wlib, ... }:
    {
      imports = [
        wlib.wrapperModules.zsh
        common
      ];
      env.BROWSER = "google-chrome";

      zshrc.content = ''
        _wg0_bin() {
          command -v wg-quick || echo "$(nix build nixpkgs#wireguard-tools^out --no-link --print-out-paths)/bin/wg-quick"
        }
        wg0up() { sudo "$(_wg0_bin)" up wg0; }
        wg0down() { sudo "$(_wg0_bin)" down wg0; }

        # OpenGL apps built by Nix don't find this non-NixOS box's GPU
        # driver on their own -- see docs/non-nixos.md. nixGL lives in
        # its own profile, not workLaptop's, since its build is
        # inherently impure (inspects this machine's live GPU driver).
        #
        # The nixGL indirection itself lives in the `alacritty-nixgl`
        # executable (modules/alacritty-nixgl.nix), since GNOME's
        # Ctrl+Alt+T and .desktop launches need a real binary and can't
        # see a shell function; this just makes plain `alacritty` reach
        # the same launcher when typed interactively.
        alacritty() { alacritty-nixgl "$@"; }
        update-nixgl() {
          nix profile upgrade --impure --profile "$HOME/.nix-profile-nixgl" '.*'
        }
      '';
    };
}
