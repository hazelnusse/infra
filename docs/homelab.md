# Homelab on `librem`

Web apps run on `librem` behind Caddy at `https://<name>.dlpeterson.com`. The
framework is `modules/homelab.nix`, and librem's settings are in
`modules/hosts/librem-homelab.nix`.

## How names, certificates and routing fit together

- **Certificate.** One Let's Encrypt certificate covers `dlpeterson.com` and
  `*.dlpeterson.com`. `security.acme` obtains it with the Cloudflare DNS-01
  challenge, so no app has to be reachable from the internet.
  - The `acme-cloudflare.env` sops template supplies `CF_DNS_API_TOKEN`.
  - The Let's Encrypt account has no contact email; Let's Encrypt no longer
    sends expiry mail. Don't add one through `LEGO_EMAIL`: the NixOS module
    finds the account key by the email in the Nix config, so an email it
    doesn't know makes every run force a new certificate, and that runs into
    Let's Encrypt's limit of 5 per week for the same names.
  - A manual run (`systemctl start acme-order-renew-dlpeterson.com`) should
    do nothing until about 30 days before expiry.
  - `LEGO_DNS_PROPAGATION_WAIT=60s` turns off lego's own propagation checks.
    The router's DNS Director would answer them from AdGuard's cache.
  - The `acme-renew-dlpeterson.com` timer renews the certificate.
  - Its key is ECDSA P-384 (`keyType = "ec384"`). Changing the key type makes
    the next deploy order a new certificate, which takes about 2 minutes.
- **Routing.** Caddy has one virtual host per service, each a `reverse_proxy` to
  `127.0.0.1:<port>`. It also serves `home.dlpeterson.com`, an index page
  generated from the list of services. Every virtual host accepts TLS 1.3
  only; see `docs/crypto.md`.
- **Names.** On the LAN, AdGuard Home on `pi4` rewrites every private
  homelab name (`homelab.privateHostNames`) to `librem`
  (`modules/hosts/pi4-adguardhome.nix` reads them from librem's
  configuration). Deploy `pi4` whenever a service is added or removed.
  Public services (`id.`, `hs.`) are left to public DNS (see `docs/dns.md`),
  so they resolve the same at home, on the tailnet and away; at home they
  reach librem through the router's NAT loopback. The apex, `www` and mail
  records are untouched.

## DNS and ad blocking (`pi4`)

AdGuard Home (`modules/adguardhome.nix`) answers DNS for the LAN and the
tailnet.

- **Declarative only.** `mutableSettings = false`: every start overwrites
  the live config with the Nix one. Changes made in the web UI last until
  the next restart, so make them in the repo instead.
- **Upstreams:** Quad9 and Cloudflare over DNS-over-HTTPS, found through
  plain `9.9.9.9` / `1.1.1.1` (`bootstrap_dns`).
- **Blocking:** Steven Black's unified hosts, the AdGuard DNS filter and
  HaGeZi's Pro list (the latter two via AdGuard's HostlistsRegistry).
  Allowlist entries are
  `user_rules` (`@@||domain^`), currently LG ThinQ onboarding.
- **Web UI:** `http://192.168.50.234` (LAN) or pi4's tailnet address, user
  `admin`. The password is in Bitwarden; sops holds only its bcrypt hash
  (`adguard-admin-password-hash` in `secrets/pi4.yaml`), which replaces a
  placeholder in the config at service start. To change it:

  ```
  hash=$(nix shell nixpkgs#apacheHttpd -c \
    htpasswd -nBC 10 admin | cut -d: -f2)
  sops set secrets/pi4.yaml \
    '["adguard-admin-password-hash"]' "\"$hash\""
  unset hash
  ```

  Then deploy `pi4`.

- **Query log** is kept 24 h and statistics 7 days, to limit SD card writes.
- **Firewall:** DNS (53) and the UI (80) are open only on `end0` (LAN),
  `tailscale0` and `wg0` (WireGuard clients).
- **Checking it:** `systemctl status adguardhome`, `journalctl -u
adguardhome`, and from `pi4` `dig @127.0.0.1 doubleclick.net` (expect
  `0.0.0.0`).
- **Reachability.** The router forwards TCP 443 to librem, so Caddy decides
  who gets in:
  - A service with `public = true` (Pocket ID at `id.`, Headscale at `hs.`)
    answers anyone.
  - Every other service, and `home.`, answers only clients in
    `homelab.trustedNetworks`: loopback, the LAN and the tailnet. Anyone else
    has the connection dropped (`abort`) before any request reaches the app.
    This works because the port forward keeps the client's real address and
    nothing sits in front of Caddy.

## Accounts and remote access

**Pocket ID** (`https://id.dlpeterson.com`, `modules/pocket-id.nix`) is the one
login for every app. It has no passwords, only passkeys, and no open
registration.

- `pocket-id-encryption-key` in sops encrypts parts of its database. It is
  also in Bitwarden. Without it, a restored database is useless.
- Groups: `admins`, `family`, `friends`. Each app's OIDC client in Pocket ID
  lists the groups allowed to use it.
- It signs ID tokens with an ES384 (P-384) key kept in its database. Any new
  app must accept ES384 ID tokens (Actual needed a patch). To replace the key,
  run this on librem with Pocket ID stopped, then start it and restart
  `headscale`, `homebox` and `mealie`, which read the algorithm only at
  startup:
  ```
  start=$(systemctl show pocket-id -p ExecStart | grep -o '/nix/store/[^ ;]*')
  systemd-run --wait --pipe --collect -p User=pocket-id \
    -p WorkingDirectory=/var/lib/pocket-id \
    -p EnvironmentFile=$(systemctl show pocket-id -p EnvironmentFiles \
      | grep -o '/nix/store/[^ ]*env-vars') \
    -p LoadCredential=ENCRYPTION_KEY_FILE:/run/secrets/pocket-id-encryption-key \
    bash -c "$(sed 's/^exec .*pocket-id$/& key-rotate --alg ES384 --yes/' $start)"
  ```
- **Invite someone:** Administration → Users → add the user with an email
  address (Mealie matches accounts by email), then add them to a group
  under User Groups (usually `family`). Without a group allowed by an
  app's client, Pocket ID refuses that app with "You are not allowed to
  access this service". Then send them a one-time login link (the user's ⋯
  menu). It works once, so they should open it in Safari, Chrome or
  another full browser: in-app browsers such as Telegram's cancel the
  passkey prompt. If anything fails, make a new link.
- **Passkeys:** one synced passkey (Bitwarden, iCloud Keychain, Google
  Password Manager) covers all of a person's devices. Someone whose
  passkey lives on a single device should add a second one. Either way,
  a new one-time login link lets them register a passkey again.

**Headscale** (`https://hs.dlpeterson.com`, `modules/headscale.nix`,
`modules/hosts/librem-headscale.nix`) coordinates the tailnet. Devices use the
official Tailscale clients and talk to each other directly, or through
Tailscale's public DERP relays.

- Logging in goes through Pocket ID: the OIDC client "Headscale" allows the
  groups `admins` and `family`. Its secret is `headscale-oidc-secret` in sops.
- Tailnet DNS: MagicDNS names are `<device>.tail.dlpeterson.com`. Every private
  homelab name resolves to librem's tailnet address (`100.64.0.1`) through
  `extra_records`. Every other name goes to AdGuard Home on `pi4`, through
  its tailnet address, so tailnet devices get ad blocking at home and away.
  If `pi4` or the home internet connection is down, tailnet devices can't
  resolve any name and seem to have no internet at all. Work around it by
  turning off "Use Tailscale DNS" in the app, or `tailscale set
--accept-dns=false`.
- There is no ACL policy yet, so every device can reach every other one. Write
  one before giving `friends` access.
- `tailscaled` runs with `--no-logs-no-support`, so it sends no logs to
  Tailscale Inc.

**Join a device:**

- **NixOS:** import `flake.modules.nixos.tailscale`, deploy, then:

  ```
  sudo tailscale up \
    --login-server=https://hs.dlpeterson.com \
    --operator=$USER
  ```

  Open the URL it prints and sign in.

- **Phone:** in the Tailscale app, choose a custom coordination server
  `https://hs.dlpeterson.com` before signing in.
  - iOS: Settings → Accounts → ⋯ → "Use custom coordination server".
  - Android: tap the version number in the ⋮ menu five times → "Change
    server".
- **librem itself** is in the Headscale user `server`. It joined with a
  one-time pre-auth key and `--accept-dns=false`, so it keeps using LAN DNS.
  To rejoin:

  ```
  headscale preauthkeys create --user 1 --expiration 10m
  tailscale up --login-server=https://hs.dlpeterson.com \
    --authkey=<key> --accept-dns=false --hostname=librem
  ```

  If its tailnet address ever changes, update `extra_records` in
  `modules/hosts/librem-headscale.nix`.

- **Remove a device:** `headscale nodes list`, then
  `headscale nodes delete -i <id>`.

## Apps

Each app signs in through its own OIDC client in Pocket ID (allowed groups
`admins` and `family`). Its client ID is in `modules/hosts/librem-<app>.nix`
and its secret is `<app>-oidc-secret` in sops. The apps' own passwords and
self-registration are off.

- **Homebox** (`https://homebox.dlpeterson.com`, `modules/homebox.nix`): home
  inventory. Callback `/api/v1/users/login/oidc/callback`. Everyone gets an
  empty inventory ("collection") on first sign-in; to share yours, create an
  invitation in its settings and have them accept it.
- **Actual** (`https://actual.dlpeterson.com`, `modules/actual.nix`):
  budgeting. Callback `/openid/callback`. The first person to sign in became
  the server owner; everyone else allowed by Pocket ID gets an account on first
  sign-in. Actual doesn't check groups itself, so the client's allowed groups in
  Pocket ID are what keep others out. Data is in `/var/lib/private/actual`
  (it runs as a dynamic user): `server-files/account.sqlite` for users, and
  per budget a `file-<id>.blob` snapshot plus a `group-<id>.sqlite` of later
  changes.
  Actual only accepts RS256-signed ID tokens
  ([actualbudget/actual#6524](https://github.com/actualbudget/actual/issues/6524)).
  `modules/patches/actual-id-token-alg.patch` is the server part of the open
  fix, [actualbudget/actual#9608](https://github.com/actualbudget/actual/pull/9608),
  which makes it use the algorithm Pocket ID advertises. Drop the patch once a
  release with that fix reaches nixpkgs.
- **Mealie** (`https://mealie.dlpeterson.com`, `modules/mealie.nix`): recipes
  and meal plans. Callback `/login`. Members of `family` get an account on
  first sign-in, and members of `admins` become Mealie admins. Its secret
  reaches the service through the `mealie.env` sops template. Mealie creates a
  default admin (`changeme@example.com` / `MyPassword`) in a new database, and
  `ALLOW_PASSWORD_LOGIN=false` only hides the password form, so Caddy refuses
  `/api/auth/token`, the one route that accepts passwords.
- **Paperless-ngx** (`https://paperless.dlpeterson.com`, `modules/paperless.nix`):
  scanned documents, OCR'd and searchable. Callback
  `/accounts/oidc/pocket-id/login/callback/`. Its secret reaches the service
  inside `PAPERLESS_SOCIALACCOUNT_PROVIDERS`, written by the `paperless.env`
  sops template. Everyone allowed by Pocket ID gets an account on first
  sign-in. Groups from Pocket ID are copied to the Paperless groups of the
  same name at every sign-in, and `admins` makes someone a Paperless
  superuser (losing it in Pocket ID takes it away at the next sign-in). No one
  has a local password; if Pocket ID is ever unusable, run
  `paperless-manage createsuperuser` on librem. Caddy refuses Django's
  `/admin/`, which the login settings don't cover. Data lives in PostgreSQL
  (database `paperless`) and `/var/lib/paperless` (`media/` holds the
  originals, archived PDF/A copies and thumbnails). OCR reads English; add
  languages to `PAPERLESS_OCR_LANGUAGE` (e.g. `eng+deu`), since every
  Tesseract language is already installed.

  **After the first deploy** (needed once; it's stored in the database):
  1. Sign in first, so you become the superuser.
  2. Settings → Users & Groups: create the groups `family` and `admins`.
     Paperless only adds people to groups that already exist.
  3. Give `family` the permissions to use the app: view, add and change on
     documents, tags, correspondents, document types, storage paths, saved
     views, notes and UI settings, plus view on users and groups. Someone
     without permissions sees an empty app. UI settings is easy to miss:
     without it the web app can't load its own settings and hides every
     document, even shared ones. View on users and groups fills the user
     and group pickers in step 6 and in a document's permissions dialog.
  4. Workflows → add one named "Share with family", Sort order `1` (the
     field is required), trigger "Document Added" with no filters, and an
     Assignment action that gives edit permissions to the group `family`
     (edit includes view). New documents are then shared with the family;
     the owner can still take that off a single document.
  5. Documents uploaded before the workflow existed stay private: select
     them in the document list and use Permissions in the bulk-edit bar to
     give `family` edit.
  6. Settings → Permissions (your own settings, not Users & Groups): set
     Default Edit Permissions → Groups to
     `family`. The workflow covers only documents; without this, tags,
     correspondents, document types and saved views you create stay
     private to you. The setting is per user, so each family member sets
     it too.
  7. Have each family member sign in again so the group sync adds them.

- **Immich** (`https://photos.dlpeterson.com`, `modules/immich.nix`): photos
  and videos, one library per person. All its settings are in Nix
  (`services.immich.settings`), so the admin settings page is read-only.
  Pocket ID client callbacks: `/auth/login`, `/user-settings` and
  `app.immich:///oauth-callback` (the phone app). Pocket ID signs ID tokens
  with ES384, which Immich has to be told (`signingAlgorithm`). Everyone
  allowed by Pocket ID gets an account on first sign-in. Admin rights come
  from the `immich_role` claim: the `admins` group in Pocket ID carries the
  custom claim `immich_role = admin`, re-read at every sign-in. Password login
  is off. Originals are stored by date (`library/<user>/<year>/<date>/`), so
  they can be browsed without Immich. Videos are transcoded on the Intel GPU
  through VA-API; faces and smart search run on the CPU, with models cached in
  `/var/cache/immich`. Data lives in PostgreSQL (database `immich`) and
  `/var/lib/immich`; thumbnails and transcoded videos aren't backed up, since
  Immich regenerates them.

  **After the first deploy** (once): Immich only accepts sign-ins after an
  admin exists, and its setup page creates that admin with a password. Create
  it from librem with the email address of your Pocket ID account and a
  password nobody keeps; your first Pocket ID sign-in then links to it by
  email, and password login stays off:

  ```
  read -r email
  curl -sf http://127.0.0.1:2283/api/auth/admin-sign-up \
    -H 'Content-Type: application/json' \
    -d "{\"email\": \"$email\", \"name\": \"Admin\",
      \"password\": \"$(tr -dc A-Za-z0-9 </dev/urandom | head -c 40)\"}"
  ```

  **Importing Google Photos:** request a Google Takeout of Google Photos only,
  create an API key in Immich (Account settings → API keys), then on the
  machine holding the archives:

  ```
  read -rs IMMICH_KEY
  nix run nixpkgs#immich-go -- upload from-google-photos \
    --server https://photos.dlpeterson.com --api-key "$IMMICH_KEY" \
    --dry-run ~/Downloads/takeout-*.zip
  ```

  Then run it again without `--dry-run`, and delete the API key afterwards.
  immich-go reads the JSON files next to each photo for dates, places and
  albums.

## Adding a service

1. Write a module for the app, usually the nixpkgs service bound to
   `127.0.0.1` on a free port.
2. Register it in librem's configuration:

   ```nix
   homelab.services.mealie = {
     port = 9000;
     description = "Recipes";
     backupPaths = [ "/var/lib/mealie" ];
     sqliteDatabases = [ "/var/lib/mealie/mealie.db" ];
   };
   ```

   List every SQLite database in `sqliteDatabases` and every PostgreSQL
   database in `postgresDatabases`, so it is backed up from a consistent copy
   (see Backups). `backupExclude` leaves out paths under `backupPaths` that
   can be rebuilt, such as a search index. Add `public = true` only if people outside
   the LAN and tailnet must reach it without the tailnet, and add its public
   DNS record.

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
- **Access.** librem logs in with its own key,
  `/var/lib/restic-storagebox/id_ed25519`. It was made on librem, never
  leaves it and isn't in the repo or the backups. The box's host key is
  pinned in `programs.ssh.knownHosts`. The box's `.ssh/authorized_keys`
  holds the public key twice, in OpenSSH and RFC4716 format.
  A `Host` block for the box in `/etc/ssh/ssh_config` sets its port, key
  and algorithms; restic runs plain `ssh`, which reads it. It allows only
  post-quantum hybrid key exchange and AES-256-GCM (see `docs/crypto.md`).
  If backups start failing with "no matching key exchange method", Hetzner
  has changed what the box offers: check with
  `ssh -F /etc/ssh/ssh_config -vv <user>@<box>` (the `ssh` on `PATH` is
  this repo's wrapper, which reads only its own config) and update the
  block.
- **After a reinstall.** librem needs a new key before backups work again:

  ```
  install -d -m 0700 /var/lib/restic-storagebox
  ssh-keygen -t ed25519 -N "" -C librem-restic-host \
    -f /var/lib/restic-storagebox/id_ed25519
  ```

  Then add its public key to the box, using the Hetzner console or another
  key the box already accepts, as in "Restoring from another machine".

- **SQLite.** Copying a database file while the app writes to it can give a
  corrupt backup. So before each run, `homelab.backupPrepareCommand` copies
  every listed database with `sqlite3 .backup` into `/var/backup/sqlite/`
  (named `<service>-<file>`), and restic skips the live files. Entries may be
  shell globs (Actual's per-budget `group-*.sqlite`).
- **PostgreSQL.** The server is pinned to `postgresql_19` in the framework,
  so a nixpkgs default change can't start a major upgrade unnoticed. Before
  each run every listed database is dumped with `pg_dump -Fc` into
  `/var/backup/postgres/<service>-<db>.dump`, and restic skips the live data
  directory.
- **Restoring a service.** Restore its whole data directory, not just the
  databases: apps keep state next to them (Actual's `.migrate` records which
  schema migrations have run, and without it Actual refuses to start).

  ```
  systemctl stop actual
  restic-storagebox restore latest --target /root/r \
    --include /var/lib/private/actual --include /var/backup/sqlite
  rm -rf /var/lib/private/actual
  cp -a /root/r/var/lib/private/actual /var/lib/private/actual
  ```

  Then copy each `/root/r/var/backup/sqlite/<service>-<file>` over
  `<file>` in the restored directory, give everything the directory's owner
  (`chown -R --reference=<dir> <dir>`, or the app can't write its database),
  start the service and delete `/root/r`.

  For Paperless, restore `/var/lib/paperless` the same way, then reload the
  database from its dump:

  ```
  systemctl stop paperless-web paperless-consumer paperless-task-queue \
    paperless-scheduler
  restic-storagebox restore latest --target /root/r \
    --include /var/lib/paperless --include /var/backup/postgres
  rm -rf /var/lib/paperless
  cp -a /root/r/var/lib/paperless /var/lib/paperless
  runuser -u postgres -- pg_restore --clean --if-exists -d paperless \
    /root/r/var/backup/postgres/paperless-paperless.dump
  systemctl start paperless-scheduler
  paperless-manage document_index reindex
  paperless-manage document_sanity_checker
  ```

  The search index isn't backed up; the reindex rebuilds it. The sanity
  checker compares every document's checksum with its file.

  To test a backup without touching the live service, restore into
  `/root/r` as above and load the dump into a scratch database:

  ```
  runuser -u postgres -- createdb paperless_drill
  runuser -u postgres -- pg_restore -d paperless_drill \
    /root/r/var/backup/postgres/paperless-paperless.dump
  ```

  Compare `select count(*) from documents_document` in both databases, check
  one original under `media/documents/originals` with `sha256sum`, then
  `dropdb paperless_drill` and delete `/root/r`.

  Immich works the same way: stop `immich-server`, restore `/var/lib/immich`
  and `/var/backup/postgres/photos-immich.dump`, reload the dump with
  `pg_restore --clean --if-exists -d immich`, start it again, then run the
  "Generate thumbnails" and "Transcode videos" jobs for missing assets
  (Administration → Jobs). For a drill, load the dump into `immich_drill`,
  compare `select count(*) from asset`, and compare `sha256sum` of a few
  restored originals under `library/` with the live files.

- **Retention.** 7 daily, 5 weekly and 12 monthly snapshots. Each run also
  checks the repository and reads 5% of the stored data back.
- **Ransomware protection.** The Storage Box takes its own snapshots daily
  at 14:00 UTC, after the backup (Hetzner console → Storage Box →
  Snapshots), which librem's key can't delete. "Display snapshot
  directory" stays off, so librem can't see them over SFTP.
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
