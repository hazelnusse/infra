# Testing

`nix flake check` runs everything: evaluation of every NixOS host, formatting
(treefmt), the dendritic-pattern flake-file sanity check, and the
`runNixOSTest` VM checks under `modules/tests/`.

## Running locally

```
nix flake check
```

or target a single check directly, e.g. to iterate on one VM test without
rebuilding everything else:

```
nix build .#checks.x86_64-linux.<name> -L
```

`-L` streams the VM's console output live, which is the fastest way to
debug a failing test.

## What the VM checks cover

- `vm-smoke-test` — boots a bare NixOS VM to `multi-user.target`. Exists to
  prove the test infrastructure itself (and KVM acceleration) works, not to
  test any of this repo's modules.
- `base-x86-efi-pc-boot` — boots a VM importing the `base` + `x86-efi` + `pc` module
  groups (the same combination `p14s-personal` imports today), and asserts
  the system reaches `multi-user.target`, `sshd.service` comes up, and
  `systemctl is-system-running --wait` succeeds (no failed units, GNOME
  included). New group combinations get their own check here as new hosts
  are added.
- `adguardhome-dns` — starts the `base` + `adguardhome` module groups in a
  systemd-nspawn container (`containers.machine` rather than
  `nodes.machine`) with a local blocklist, and asserts a listed domain is
  blocked, an allowlisted one isn't, a rewrite answers locally, and the
  admin login accepts only the password whose hash was injected.
  Containers share the host kernel and need no KVM, so this one also runs
  on the aarch64 runner, the platform pi4 runs AdGuard Home on.

## Container tests

Container tests need the Nix daemon to allow builds with a range of
UIDs (the `uid-range` system feature). The `pc` module group sets this
up on p14s-personal and nuc (`modules/nix/container-tests.nix`) and CI
sets it in `extra_nix_config`. Elsewhere, add to the daemon's `nix.conf`:

```
auto-allocate-uids = true
extra-experimental-features = auto-allocate-uids cgroups
extra-system-features = uid-range
```

Without it, `nix flake check` refuses to build `adguardhome-dns` with a
missing system feature error.

## KVM acceleration

These tests run dramatically faster with hardware-accelerated KVM than
without it (seconds vs. minutes, via QEMU's TCG software fallback). On a
Linux dev machine, confirm `/dev/kvm` exists and is accessible
(`ls -l /dev/kvm`, and that your user is in the `kvm` group). CI gets this
automatically via `cachix/install-nix-action`'s `enable_kvm: true` default
(handles the udev rule) combined with `system-features = kvm` in
`extra_nix_config` (tells Nix's build sandbox it's allowed to pass
`/dev/kvm` through to the build).

## Caching

CI reads from and pushes to the public Cachix cache `hazelnusse` via
`cachix/cachix-action`. Store paths are substituted on demand, next to
cache.nixos.org, and after each run the paths it built are pushed;
anything already on cache.nixos.org is skipped, so the cache holds only
what this repo builds (host toplevels, VM tests, wrappers). Pushing needs
the `CACHIX_AUTH_TOKEN` repo secret; runs without it, such as PRs from
forks, still read from the cache.

`nix flake check` only runs the checks for the platform it runs on, so
CI runs it once per platform: `flake-check (x86_64-linux)` on an x86_64
runner and `flake-check (aarch64-linux)` on GitHub's arm64 runner. A
final `flake-check` job, the one the ruleset requires, fails unless
every platform passed, so adding a platform needs no ruleset change.
The arm64 run builds the pi4 system, so `deploy-pi4` downloads it from
the cache instead of building it under qemu emulation. The VM tests
are defined only for x86_64-linux: GitHub's arm64 runners have no KVM,
and under software emulation they time out; container tests run on
both. `workLaptop` is x86_64-only too, since the laptop is.
