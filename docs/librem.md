# librem (Librem Mini v2)

Headless server in the closet: i7-10510U, 32 GB RAM, 1 TB NVMe. It runs
Purism coreboot + SeaBIOS (no PureBoot) and boots GRUB in BIOS mode. There
is no TPM.

## Disk layout

`modules/hosts/librem-disko.nix` lays out the NVMe as GPT with three
partitions:

- a 1 MiB BIOS boot partition for GRUB
- a 1 GiB unencrypted ext4 `/boot`
- LUKS2 holding ext4 `/`

Swap is zram.

## Console

The HDMI port shows up as `DP-2`; it sits behind an onboard DP-to-HDMI
converter. When i915 takes over from the firmware framebuffer, the monitor can
stay black even though it reports a signal. Unplugging and replugging the HDMI
cable brings back the console.

## Unlocking after a reboot

The disk unlocks on its own whenever `pi4` is reachable on the LAN.

LUKS has two keyslots:

- slot 0: the passphrase
- slot 1: a random key

The random key is stored only as `/etc/secrets/initrd/cryptroot.jwe`, encrypted
against the Tang server on `pi4` (`modules/tang.nix`). That file is not in this
repo. The bootloader copies it into the initrd secrets in `/boot`.

At boot the initrd:

1. Gets DHCP.
2. Waits up to about 5 minutes for Tang to answer, since `pi4` boots slower
   after a power cut.
3. Runs `clevis decrypt` to recover the key.

If Tang never answers, the passphrase prompt appears instead.

The initrd also runs an SSH server on port 2222, with its own host keys
(ML-DSA-44 + Ed25519, and Ed25519) separate from the main system's. To
unlock manually:

```
ssh -t -p 2222 root@192.168.50.42 \
  systemd-tty-ask-password-agent
```

Enter the LUKS passphrase. `-t` matters: without a TTY the passphrase echoes
and there is no prompt. Boot then continues and the normal SSH server comes
up on port 22. After a manual unlock the system shows `degraded`, because the
initrd's failed `cryptsetup-clevis-cryptroot` carries over. Clear it with
`systemctl reset-failed`. If Tang is down, the prompt only appears once the
5-minute wait is over.

### Binding (or re-binding) to Tang

Do this after replacing `pi4` or losing its SD card, since Tang's keys live in
`/var/lib/private/tang` and are not backed up. Do it in steps, not one pasted
block.

1. Get the Tang signing key thumbprint. Run this from `librem`, because Tang
   only answers the LAN, so `tang-show-keys` on `pi4` itself hangs:

   ```
   clevis encrypt tang \
     '{"url":"http://192.168.50.234:7654"}' \
     </dev/null >/dev/null
   ```

   It prints the thumbprint and asks you to trust it. Compare it against the
   file names in `/var/lib/private/tang/` on `pi4`.

2. On `librem`, with `clevis` and `openssl` on `PATH`, write a new key and
   bind it (`<thp>` is the signing key thumbprint):

   ```
   umask 077
   openssl rand -base64 48 | tr -d '\n' > /run/cryptroot.key
   clevis encrypt tang \
     '{"url":"http://192.168.50.234:7654","thp":"<thp>"}' \
     < /run/cryptroot.key > /etc/secrets/initrd/cryptroot.jwe
   clevis decrypt < /etc/secrets/initrd/cryptroot.jwe \
     | cmp - /run/cryptroot.key
   ```

3. Add the key to LUKS. It asks for the passphrase. When re-binding, first
   remove the old slot with `cryptsetup luksKillSlot <dev> 1`.

   ```
   cryptsetup luksAddKey \
     /dev/disk/by-partlabel/disk-main-root /run/cryptroot.key
   ```

4. Remove the key file with `shred -u /run/cryptroot.key`, then redeploy so
   the bootloader repacks the initrd secrets.

The binding stops a stolen `librem` (or its NVMe) from unlocking. It does not
help if `pi4` is taken along with it.

## Fresh install

1. Boot the NixOS minimal ISO from USB. If SeaBIOS doesn't offer it,
   press Esc at power-on.
2. Set a root password on the live system and add your key:
   `sudo passwd root`, then `ssh-copy-id root@<ip>` from the p14s.
3. Put the extra files in place:
   - Host keys go under a staging directory (`<dir>/etc/ssh/` and
     `<dir>/etc/secrets/initrd/`). The initrd needs both
     `ssh_host_mldsa44_ed25519_key` and `ssh_host_ed25519_key`
     (`ssh-keygen -t mldsa44-ed25519` and `-t ed25519`), or the bootloader
     install fails.
   - The sops key goes in `<dir>/var/lib/sops-nix/key.txt`. Its public key
     (`age-keygen -y`) must match `&librem` in `.sops.yaml`.
   - If you generate a new sops key, update `.sops.yaml` and re-encrypt
     `secrets/librem.yaml` (see "Changing keys" in `docs/secrets.md`).
4. Write the LUKS passphrase to a local file, without a trailing newline.
5. Install:

   ```
   nix run github:nix-community/nixos-anywhere -- \
     --flake .#librem \
     --disk-encryption-keys /tmp/disk.key <local-passphrase-file> \
     --extra-files <dir> \
     root@<ip>
   ```

6. Delete the local passphrase file and the staged private keys once the
   machine boots and unlocks.

## withings-sync

`withings-sync.timer` runs every 3 hours with up to 1 hour of random delay, and
uploads new Withings weigh-ins to Garmin Connect (`modules/withings-sync.nix`).
The Garmin username comes from the sops secret `withings-sync-env`. No passwords
are stored, only tokens in `/var/lib/withings-sync`. The tokens refresh
themselves on each run. Runs that find no new measurements log
`ERROR - No measurements to upload`. That is not a failure.

If the state directory is lost or a token stops working, sign in again. Both
steps are interactive.

1. Withings: open the printed URL, approve access, then paste the code within
   about 30 s.

   ```
   ssh -t root@192.168.50.42 \
     runuser -u withings-sync -- \
     withings-sync \
     --config-folder /var/lib/withings-sync \
     --fromdate <yyyy-mm-dd> --no-upload -v
   ```

2. Garmin: enter the username, password and MFA code if asked.

   ```
   ssh -t root@192.168.50.42 \
     runuser -u withings-sync -- \
     withings-sync-garmin-login
   ```

Uploads start from the `last_sync` timestamp in `.withings_user.json`. On a
fresh sign-in it defaults to midnight today, so weigh-ins from earlier today
get uploaded again. Set it to the current time with `jq` if they are already
in Garmin. A run with `--fromdate` neither reads nor updates `last_sync`.

Garmin rejects logins that happen too often (SSO 401/403). Don't trigger the
service in a tight loop.

## Renovate

`renovate.timer` runs Renovate once a day, with up to 1 hour of random delay,
on `hazelnusse/cc_kitt` only (`modules/renovate.nix`). It acts as the GitHub
App `hazelnusse-renovate`, which is installed on cc_kitt alone. Each run mints a
one-hour installation token from the App's private key, the sops secret
`renovate-github-app-key`, so no long-lived token is stored.

Renovate regenerates cc_kitt's `MODULE.bazel.lock` and `tools/preset.bazelrc`
in its own pull requests. That runs cc_kitt's Bazel, which needs Nix and
nix-ld on this host. `allowedCommands` permits only the preset update; add an
entry there only together with the cc_kitt change that needs it.

Regenerating them runs a new release's code before anyone has reviewed it, so
the service can't reach loopback, the LAN or the tailnet, only the internet.
Bazel therefore runs in `--batch` mode, with no server to talk to over
loopback, set by the `/etc/bazel.bazelrc` the service sees. The service also
sees its own `/etc/resolv.conf`, with public resolvers, since Nix queries DNS
itself and the LAN's DNS server is out of reach.

To run it now and follow the log:

```
ssh root@192.168.50.42 systemctl start --no-block renovate
ssh root@192.168.50.42 journalctl -fu renovate
```

If the key leaks or is lost, generate a new one on the App's settings page,
replace `renovate-github-app-key` with `sops secrets/librem.yaml`, deploy, and
delete the old key on GitHub.
