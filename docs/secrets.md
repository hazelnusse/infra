# Secrets

Secrets are managed with [sops-nix](https://github.com/Mic92/sops-nix), wired
into every NixOS host via `flake.modules.nixos.base` (`modules/sops.nix`).

Each host gets its own secrets file, `secrets/<hostname>.yaml`, encrypted
only for the recipients that need it — that host's own key plus your
personal key. `pi4`'s first secret (`root-password-hash`, in
`secrets/pi4.yaml`) is the working example this doc now assumes; a new
host's secrets get their own new file rather than being added to an
existing one, so a compromised host's key only ever exposes that host's own
secrets, not every host's.

## How it works

Every key is a post-quantum hybrid [age](https://age-encryption.org) key
(ML-KEM-768 + X25519, made with `age-keygen -pq`; public keys start
`age1pq1`). The secrets files are in a public repository, so their old
versions stay readable forever to anyone who can one day break the
encryption; see `docs/crypto.md`.

Each host decrypts its own secrets at boot/activation with its own key,
`/var/lib/sops-nix/key.txt` (`sops.age.keyFile`, set in `base`). The key was
generated on the host and never leaves it. Decrypted secrets land in
`/run/secrets` (tmpfs, wiped on reboot), never in the Nix store.

## Editing secrets

```
sops secrets/pi4.yaml
```

This decrypts to a temporary file, opens `$EDITOR`, and re-encrypts on save
(uses `secrets/pi4.yaml`'s recipients from `.sops.yaml` automatically,
including for a brand-new file that doesn't exist yet). Needs a private key
it can decrypt with — see "Your own key" below.

## Adding a new secret to an existing host

Add a `configurations.nixos.<host>.module`-scoped `sops.secrets.<name> = { };`
declaration (see `modules/hosts/pi4-secrets.nix` for the pattern), then
reference `config.sops.secrets.<name>.path` wherever the decrypted value is
needed (e.g. `users.users.root.hashedPasswordFile`). The `sops.defaultSopsFile`
set per-host already points at that host's `secrets/<hostname>.yaml`, so a
bare `sops.secrets.<name> = { };` is enough — no need to repeat the file path
per secret.

## Adding a new host

Give the host its own key before it first needs a secret. On a running host
(as root):

```
install -d -m 0700 /var/lib/sops-nix
(umask 077; nix shell nixpkgs#age -c \
  age-keygen -pq -o /var/lib/sops-nix/key.txt)
nix shell nixpkgs#age -c age-keygen -y /var/lib/sops-nix/key.txt
```

For a fresh install with nixos-anywhere, generate the key into
`<dir>/var/lib/sops-nix/key.txt` on your laptop instead and pass
`--extra-files <dir>`, so secrets decrypt on the first boot.

Add the printed `age1pq1…` public key as a new `&<hostname>` entry and a new
`creation_rules` block in `.sops.yaml` (copy `pi4`'s as a template), then
create that host's own secrets file the same way as above
(`sops secrets/<hostname>.yaml`) — a fresh file, not an addition to another
host's.

## Changing keys

After changing a recipient in `.sops.yaml`, re-encrypt each affected file
**and** give it a new data key:

```
sops updatekeys -y secrets/<host>.yaml
sops rotate -i secrets/<host>.yaml
```

`updatekeys` alone keeps the old data key, so anyone holding a removed key,
or the file's old versions in git history, could still decrypt the new file.

A host's key file isn't backed up, like its SSH host keys. If a host is
rebuilt, give it a new key and re-encrypt its file with your key.

## Your own key

Editing secrets from your own laptop needs a personal age private key
capable of decrypting them (its public key is already in `.sops.yaml`,
alongside each host's). Keep it somewhere durable, not just a bare file on
one machine — a private note in Bitwarden (which the household already
uses) is a reasonable place, since it's already backed up and shared across
your own devices. (Done: the `AGE-SECRET-KEY-PQ-1…` line in
`~/.config/sops/age/keys.txt` is saved there.)

## Looking up a plaintext value

Bitwarden isn't integrated with sops-nix in any automated way — it's just
where you look up a secret's plaintext value before typing it into
`sops edit`/`sops <file>`. For a password specifically, hash it first
(`nix shell nixpkgs#mkpasswd --command mkpasswd -m yescrypt`, entered
interactively so the plaintext never lands in shell history) and paste the
resulting hash, not the plaintext, if the consumer expects a
`hashedPasswordFile`-style value — that's how `pi4`'s root password is
handled.
