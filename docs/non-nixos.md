# Non-NixOS deployment

`packages.workLaptop` (`modules/work-laptop.nix`) bundles every package in
`packageSets.workLaptop` into a single installable. That set is explicit:
it shares the portable lists in `modules/packages.nix` with `base` and
`pc`, but nothing added to `base` or `pc` reaches it unless also added to
`workLaptop`. It ships the same wrapped
`git`/`tmux`/`starship`/`zsh`/`nixvim` binaries as any NixOS host, with zero
`$HOME` or username assumptions. This applies to any machine where Nix runs
as an add-on package manager rather than as the OS itself — the motivating
case is the corporate-managed Ubuntu 24.04 work laptop, with a different
login username and no root-level takeover of the machine, but nothing here
is Ubuntu-specific.

## Prerequisite: installing Nix itself

**Not resolved by this repo.** Nix needs to be installed on the target
machine as an add-on package manager (no root-level NixOS, no taking over
the machine) before any of the below works. The exact install method
(daemon vs. single-user, whether it needs `sudo` at all) depends on real
constraints on that specific machine — locked-down `sudo` policy,
EDR/endpoint software that reacts to a new system daemon, disk
encryption/mount restrictions — that have to be checked against the
actual machine, not assumed here.

## Using the CI binary cache

CI builds `workLaptop` and pushes it to the public Cachix cache
`hazelnusse`. NixOS hosts trust that cache through `base`; here it takes
two lines of Nix config:

```
extra-substituters = https://hazelnusse.cachix.org
extra-trusted-public-keys = hazelnusse.cachix.org-1:23tF/zbz44/qx0jLyNnhKMuXeFEI9lbaOy5ajbTh2vs=
```

Where they go depends on how Nix was installed. Check with
`systemctl status nix-daemon`:

- **Multi-user (a `nix-daemon` is running):** the daemon does the
  downloading and ignores substituters and keys from untrusted users,
  so `~/.config/nix/nix.conf` has no effect ("ignoring untrusted
  substituter"). Append the lines to `/etc/nix/nix.conf` (or
  `/etc/nix/nix.custom.conf` if Determinate Systems' installer manages
  the former), which needs root, then
  `sudo systemctl restart nix-daemon`.
- **Single-user (no daemon):** Nix runs as you, so
  `~/.config/nix/nix.conf` works and needs no root.

Without this, everything still works, but `update` builds this repo's
own packages locally instead of downloading them.

## Installing the profile

```
nix profile add github:hazelnusse/infra#workLaptop
```

## Upgrading

Run `update` once the wrapped `zsh` (below) is your shell. When it detects
it's not on NixOS (no `/etc/NIXOS`), it builds `workLaptop` from GitHub's
`main`, then removes the profile's `workLaptop` entry and adds the new
build. `update <ref>` does the same from a branch, tag, or commit, so a PR
can be tried before merging; a later plain `update` goes back to `main`.

The entry is replaced rather than upgraded with `nix profile upgrade`,
which would keep following whatever ref it was first installed from.

## Using the wrapped zsh as your login shell

**May not work on a locked-down machine.** `chsh -s <path>` typically
requires the target shell to be listed in `/etc/shells`, and adding to
that file needs root — something you may not have on a corporate laptop.
Try:

```
chsh -s "$(readlink -f ~/.nix-profile/bin/zsh)"
```

If that's rejected, a fallback that needs no admin rights: add `exec
~/.nix-profile/bin/zsh` as the last line of whatever your actual login
shell already reads (e.g. `~/.bashrc`), so it hands off to the wrapped
zsh once it starts.

## Fixing missing prompt icons (Nerd Font glyphs)

Starship's default prompt uses Nerd Font icons (e.g. the git branch
symbol) — `nerd-fonts.jetbrains-mono` is in `packageSets.pc` so the font
files land in the profile, but two more steps are needed that Nix can't
do for you on a non-NixOS box:

1. Register the font with fontconfig — it's on disk but not yet known to
   the system font cache:

   ```
   mkdir -p ~/.local/share/fonts
   ln -s ~/.nix-profile/share/fonts/*/*.ttf ~/.local/share/fonts/
   fc-cache -f
   ```

   Confirm it registered correctly (look for `JetBrainsMono Nerd Font
Mono` specifically — that's the monospace-flagged variant GUI font
   pickers filter for; the base `Nerd Font` and `Nerd Font Propo`
   variants are proportional and won't show up in a monospace-only
   picker):

   ```
   fc-list : family | grep -i jetbrains
   ```

2. Point your terminal at it. GUI font pickers can lag behind a fresh
   `fc-cache` — they sometimes cache the font list at process (or even
   session) startup. If a newly-registered font doesn't show up in your
   terminal's font preferences, try killing and restarting the terminal
   process first (e.g. `killall gnome-terminal-server`), and a full
   logout/login or reboot if that's not enough.

   If the picker still won't list it, set it directly instead (GNOME
   Terminal example):

   ```
   PROFILE_UUID=$(gsettings get org.gnome.Terminal.ProfilesList default | tr -d "'")
   gsettings set org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$PROFILE_UUID/ use-system-font false
   gsettings set org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$PROFILE_UUID/ font 'JetBrainsMono Nerd Font Mono 12'
   ```

## Chrome comes from the OS, not from Nix

**Deliberately absent from `workLaptop`.** On a corporate-managed machine the
endpoint security tooling only recognises the Chrome build the company
provisions itself; a Nix-installed `google-chrome` is invisible to those
checks, so it must not shadow the provisioned one on `$PATH`, and it is
never added to `packageSets.workLaptop` (p14s-personal installs it
host-locally). `zsh-work` still sets `BROWSER=google-chrome`
— an unqualified name, resolved through `$PATH`, so it now picks up the OS copy
with no change needed.

## Fixing alacritty's "failed to find suitable GL configuration"

On a non-NixOS box, Nix's own bundled Mesa/GLVND doesn't correctly
negotiate with the host's actual GPU driver — especially on a hybrid
Intel+NVIDIA (Optimus-style) laptop, where the discrete NVIDIA driver
is proprietary and lives outside the Nix store entirely. NixOS wires
this up system-wide; a non-NixOS host needs
[nixGL](https://github.com/nix-community/nixGL) to bridge Nix-built
OpenGL apps to the host's real driver:

```
nix profile install --impure --profile ~/.nix-profile-nixgl github:nix-community/nixGL
```

(`--impure` is required — it inspects the live system's driver files
at build time, so this can't be folded into this repo's otherwise-pure
flake outputs. It also goes in its own separate profile rather than
alongside `workLaptop`, so `update` never has to deal with an impure
package mixed into an otherwise-reproducible profile.) This installs a `nixGL` binary that
auto-detects the right driver; `alacritty-nixgl`
(`modules/alacritty-nixgl.nix`, in `packageSets.workLaptop`) is a launcher
that runs the wrapped alacritty through it, and the `zsh-work` wrapper
(`modules/wrappers/zsh.nix`) redefines `alacritty` to reach that
launcher — no need to type `nixGL alacritty` by hand.

To upgrade nixGL itself later (separately from `update`, since it's in
its own profile), run `update-nixgl` — also defined in `zsh-work`.

## Making GNOME's Ctrl+Alt+T open alacritty

**Not resolved by this repo**: dconf is per-user mutable state on a
machine with no home-manager, so this is a one-time manual step.

Ctrl+Alt+T is handled by `gsd-media-keys`, which spawns whatever
`org.gnome.desktop.default-applications.terminal`'s `exec` key names
(the keybinding itself lives in
`org.gnome.settings-daemon.plugins.media-keys terminal` and needs no
change). On Ubuntu that key defaults to `x-terminal-emulator`, the
Debian alternatives symlink pointing at GNOME Terminal. Point it at the
launcher instead:

```
gsettings set org.gnome.desktop.default-applications.terminal exec \
  "$HOME/.nix-profile/bin/alacritty-nixgl"
```

Takes effect immediately — `gsd-media-keys` re-reads the key on every
keypress, so no logout or session restart is needed. Revert with
`gsettings reset org.gnome.desktop.default-applications.terminal exec`.

Note this has to be an **executable**, not the `alacritty` shell
function: `gsd-media-keys` spawns the process directly and never sources
a zshrc. Same for launching from the app grid — `alacritty-nixgl` ships
its own "Alacritty (nixGL)" desktop entry, separate from the wrapped
alacritty's plain "Alacritty" one (which runs without nixGL and so still
fails its GL init when started from the GNOME shell).

An absolute path through `~/.nix-profile/bin` rather than the bare name,
since a `$PATH` that happens to include the Nix profile isn't something
a session service's environment can be relied on to have. This means the
launcher must actually be installed before the key resolves: merge the
change, then run `update` (it installs from `github:hazelnusse/infra`, not
a local checkout).
