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

The initrd brings up wired DHCP and an SSH server on port 2222. That server
uses its own host key, separate from the main system's. Unlock with:

```
ssh -p 2222 root@192.168.50.42 systemd-tty-ask-password-agent
```

Enter the LUKS passphrase. Boot then continues and the normal SSH server
comes up on port 22.

## Fresh install

1. Boot the NixOS minimal ISO from USB. If SeaBIOS doesn't offer it,
   press Esc at power-on.
2. Set a root password on the live system and add your key:
   `sudo passwd root`, then `ssh-copy-id root@<ip>` from the p14s.
3. Put the extra files in place:
   - Host keys go under a staging directory (`<dir>/etc/ssh/` and
     `<dir>/etc/secrets/initrd/`).
   - The main host key's age recipient (`ssh-to-age`) must match `&librem`
     in `.sops.yaml`.
   - If you generate new keys, update `.sops.yaml` and run
     `sops updatekeys secrets/librem.yaml`.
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
