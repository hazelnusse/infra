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

## WireGuard

`wg0` (`modules/hosts/pi4-wireguard.nix`) has one peer, the work laptop at
`10.100.0.2`. Both of pi4's keys live only on pi4, in `/var/lib/wireguard`,
and aren't in the repo or any backup:

- `wg0.key`: pi4's private key. `generatePrivateKeyFile` creates it if it's
  missing. Show the public key with `wg show wg0 public-key`.
- `work-laptop.psk`: the preshared key for the laptop, made with
  `wg genpsk`. It adds a symmetric layer to the handshake, so recorded
  traffic stays safe even if X25519 is broken later.

The laptop's `/etc/wireguard/wg0.conf` has pi4's public key and the same
preshared key in its `[Peer]` section. After a reinstall of pi4, or to
change the preshared key:

```
install -d -m 0700 /var/lib/wireguard
(umask 077; wg genpsk > /var/lib/wireguard/work-laptop.psk)
systemctl restart wg-quick-wg0
wg show wg0 public-key
```

Then put the new public key and preshared key into the laptop's config.
Test from outside the LAN: on a phone hotspot, turn the phone's own Wi-Fi
off, or it shares the home connection and the test never leaves the LAN.
