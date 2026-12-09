# pi4

Raspberry Pi 4 at `192.168.50.234`, booting from its SD card. It is kept small
on purpose and runs only:

- **AdGuard Home:** DNS and ad blocking for the LAN and the tailnet (see
  [homelab.md](homelab.md)).
- **Tang:** lets `librem` unlock its disk by itself at boot (see
  [librem.md](librem.md)).
- **WireGuard:** remote access for the work laptop (see [router.md](router.md)).
- **Tailscale:** so tailnet devices can reach AdGuard Home from anywhere.

It imports the `server` aspect: a fixed time zone, and no fwupd, automatic
time zone, documentation, `nixos-rebuild` or pinned nixpkgs on the host.
Deploy it from the p14s with `nix run .#deploy-pi4`.

## Tailnet

`pi4` is in the Headscale user `server`. It joined with a one-time pre-auth
key and `--accept-dns=false`, so it resolves through its own AdGuard Home. To
rejoin, on `librem`:

```
headscale preauthkeys create --user 1 --expiration 10m
```

Then on `pi4`:

```
tailscale up --login-server=https://hs.dlpeterson.com \
  --authkey=<key> --accept-dns=false --hostname=pi4
```

Headscale's `dns.nameservers.global` holds `pi4`'s tailnet address. If it ever
changes, update it in `modules/headscale.nix` and deploy `librem`.

## EEPROM firmware updates

The update tool isn't installed on `pi4`. It is the flake package
`rpi-eeprom`, which CI builds and caches. From the p14s:

```
p=$(nix build --print-out-paths \
  .#packages.aarch64-linux.rpi-eeprom)
nix copy --to ssh-ng://root@192.168.50.234 "$p"
ssh root@192.168.50.234 "$p/bin/rpi-eeprom-update"
```

`rpi-eeprom-update` only reports by default. Add `-a` to apply an update,
then reboot `pi4`.
