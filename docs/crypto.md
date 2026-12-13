# Cryptography

What each part of this setup uses for encryption, key exchange and
signatures, following the NSA advisory "Immediate Actions to Push Toward
Post-Quantum" (PP-26-4956, December 2026).

## The rule

The advisory asks for CNSA 2.0 (ML-KEM-1024, ML-DSA-87, AES-256,
SHA-384/512), with CNSA 1.0 (P-384, RSA ≥ 3072) as the interim. Not all of
this stack can meet that, so:

1. **Key exchange:** a post-quantum hybrid wherever the software has one,
   with classical-only options removed once every client supports the
   hybrid. This is what protects against traffic or files being recorded now
   and decrypted later.
2. **Symmetric encryption:** AES-256 where it can be chosen.
3. **Signatures and certificates:** the strongest CNSA 1.0 option the
   software allows (P-384 over P-256).

## Where it stands

| Area                             | Uses                                                                                                                             | Notes                                                                                                         |
| -------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| sops secrets (`secrets/*.yaml`)  | age ML-KEM-768 + X25519 hybrid recipients; AES-256-GCM for values                                                                | Old versions in git history are X25519 only, so their values are rotated (see below)                          |
| LUKS (librem, p14s, nuc)         | aes-xts-plain64, 512-bit key (AES-256); argon2id                                                                                 | —                                                                                                             |
| restic backup data               | AES-256-CTR + Poly1305-AES; scrypt                                                                                               | —                                                                                                             |
| SFTP to the Storage Box          | Key exchange only sntrup761x25519 (or mlkem768x25519 once the box offers it); AES-256-GCM only                                   | The box runs OpenSSH 9.6, which has no ML-KEM; backups fail rather than fall back to classical key exchange   |
| Caddy TLS (librem)               | TLS 1.3 only; X25519MLKEM768 first, classical groups still allowed                                                               | Hybrid only once Android apps using the OS TLS stack offer it (Immich, Home Assistant)                        |
| Certificate (`*.dlpeterson.com`) | ECDSA P-384 leaf, P-384 chain to ISRG Root X2                                                                                    | CNSA 1.0; Let's Encrypt adds an RSA cross-sign from ISRG Root X1 for older clients                            |
| SSH (all hosts, librem initrd)   | Key exchange only mlkem768x25519 or sntrup761x25519; AES-256-GCM or ChaCha20-Poly1305; host keys ML-DSA-44 + Ed25519 and Ed25519 | The p14s client prefers AES-256-GCM (ChaCha20 for pi4, which has no AES instructions) and the ML-DSA host key |
| Pocket ID (OIDC ID tokens)       | ES384 (P-384) signing key                                                                                                        | CNSA 1.0. Actual is patched to accept it; passkeys are usually P-256, chosen by the authenticator             |
| Tang (pi4)                       | P-521                                                                                                                            | CNSA 1.0                                                                                                      |
| WireGuard (pi4 ↔ work laptop)    | X25519 + ChaCha20-Poly1305, plus a 256-bit preshared key                                                                         | The preshared key protects recorded traffic if X25519 is broken; keys stay on the hosts                       |

### sops history

Every past version of `secrets/*.yaml` is public and was encrypted only to
X25519. Re-encrypting doesn't change those versions, so a secret is only
safe from them once its value has been changed after the switch to hybrid
keys. Every secret has been changed since the switch (December 2026),
except `withings-sync-env` in `secrets/librem.yaml`. It is an identifier
rather than a secret, so its history only exposes who the account belongs
to. The old `acme-email` secret was removed rather than changed: the Let's
Encrypt account no longer has an email.

The root passwords and the AdGuard admin password are now yescrypt and
bcrypt hashes of new passwords.

The restic password was changed with `restic key add` and `key remove`,
which keeps the repository's master key. No Storage Box snapshot holds
the old key file, because automatic snapshots were only turned on
afterwards.

The Storage Box SSH key left sops: librem now keeps its own key on disk
(see `docs/homelab.md`), and the box no longer accepts the old one.
pi4's WireGuard private key left sops the same way (see `docs/pi4.md`).
