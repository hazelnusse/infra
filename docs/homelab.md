# Homelab on `librem`

Web apps run on `librem` behind Caddy at `https://<name>.dlpeterson.com`. The
framework is `modules/homelab.nix`, and librem's settings are in
`modules/hosts/librem-homelab.nix`.

## How names, certificates and routing fit together

- **Certificate.** One Let's Encrypt certificate covers `dlpeterson.com` and
  `*.dlpeterson.com`. `security.acme` obtains it with the Cloudflare DNS-01
  challenge, so no app has to be reachable from the internet.
  - The `acme-cloudflare.env` sops template supplies `CF_DNS_API_TOKEN` and the
    contact address `LEGO_EMAIL`. The address stays in sops so it isn't
    published in this repo.
  - `LEGO_DNS_PROPAGATION_WAIT=60s` turns off lego's own propagation checks.
    The router's DNS Director would answer them from Pi-hole's cache.
  - The `acme-renew-dlpeterson.com` timer renews the certificate.
- **Routing.** Caddy has one virtual host per service, each a `reverse_proxy` to
  `127.0.0.1:<port>`. It also serves `home.dlpeterson.com`, an index page
  generated from the list of services.
- **Names.** These hostnames are not in public DNS. Pi-hole on `pi4` resolves
  every `homelab.hostNames` entry to `librem` (`modules/hosts/pi4-homelab-dns.nix`
  reads them from librem's configuration). The apex, `www` and mail records are
  untouched. Deploy `pi4` whenever a service is added or removed.
- **Reachability.** Apps are LAN-only for now. Remote access comes with
  Headscale.

## Adding a service

1. Write a module for the app, usually the nixpkgs service bound to
   `127.0.0.1` on a free port.
2. Register it in librem's configuration:

   ```nix
   homelab.services.mealie = {
     port = 9000;
     description = "Recipes";
     backupPaths = [ "/var/lib/mealie" ];
   };
   ```

3. Deploy `librem`, then `pi4`.

To remove a service, delete both pieces and deploy. Its data directory stays
on disk until you delete it by hand. Its old snapshots stay in the backup
repository until pruning ages them out.

## Backups

`restic-backups-storagebox` runs every day at 03:00 (plus up to 30 minutes of
random delay). It backs up `homelab.allBackupPaths` to the Hetzner Storage Box
`u744022`, into `restic/librem` over SFTP on port 23.

- **Encryption.** restic encrypts on librem with `restic-password`. That
  password is in sops **and in Bitwarden**. Without it the backups can't be
  read.
- **Access.** librem logs in with `storagebox-ssh-key`, a dedicated key from
  sops. The box's host key is pinned in `programs.ssh.knownHosts`.
- **Retention.** 7 daily, 5 weekly and 12 monthly snapshots. Each run also
  checks the repository and reads 5% of the stored data back.
- **Ransomware protection.** The Storage Box takes its own daily snapshots
  (Hetzner console → Storage Box → Snapshots), which librem's key can't delete.
  If the restic repository is ever wiped or encrypted by an attacker, restore
  the whole `restic/` directory from one of those snapshots first.

The NixOS module installs a `restic-storagebox` wrapper with the repository
and credentials preset. Run these on librem:

```
restic-storagebox snapshots
restic-storagebox restore latest \
  --target /tmp/restore --include /var/lib/withings-sync
```

### Restoring from another machine

If librem is gone, you need four things:

- the restic password, from Bitwarden
- an SSH key the box accepts: add one in the Hetzner console, or use its
  password
- the repository path `sftp:u744022@u744022.your-storagebox.de:restic/librem`
- port 23

Then:

```
restic -r sftp:u744022@u744022.your-storagebox.de:restic/librem \
  -o sftp.command="ssh -p 23 u744022@u744022.your-storagebox.de -s sftp" \
  snapshots
```
