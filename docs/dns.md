# DNS (`dlpeterson.com`)

Not managed by this repo. The records live in the Cloudflare dashboard. This doc
records what is there and why, so the zone can be rebuilt or moved again.

- Registrar: Namecheap. Domain only; its "Advanced DNS" records are no longer
  served.
- DNS hosting: Cloudflare, Free plan. Nameservers are `alla.ns.cloudflare.com`
  and `lynn.ns.cloudflare.com`, set under Namecheap → Domain → Nameservers →
  Custom DNS. Moved from Namecheap BasicDNS on 2026-12-08.

The move was to Cloudflare rather than Namecheap's own DNS because Namecheap's
API needs an allow-listed client IP and a minimum account spend. Cloudflare's
API works from a dynamic home IP, which ACME DNS-01 and DDNS on `librem`
depend on.

## Records

Every record is **DNS only** (grey cloud):

- Proxying the Proton DKIM CNAMEs would replace them with Cloudflare IPs and
  break DKIM.
- Proxying the Netlify records would clash with Netlify's own TLS certificate.

Ignore the dashboard's "not fully protected" nag.

| Type  | Name                     | Value                                                                                           | Purpose                 |
| ----- | ------------------------ | ----------------------------------------------------------------------------------------------- | ----------------------- |
| CNAME | `@`                      | `sleepy-khorana-aefdc0.netlify.com`                                                             | Website (Netlify)       |
| CNAME | `www`                    | `sleepy-khorana-aefdc0.netlify.com`                                                             | Website (Netlify)       |
| MX    | `@`                      | `mail.protonmail.ch` (10)                                                                       | Proton mail             |
| MX    | `@`                      | `mailsec.protonmail.ch` (20)                                                                    | Proton mail             |
| TXT   | `@`                      | `protonmail-verification=022770bc39722cdd45791cbb1b74058b84150cf7`                              | Proton domain ownership |
| TXT   | `@`                      | `v=spf1 include:_spf.protonmail.ch mx ~all`                                                     | SPF                     |
| TXT   | `_dmarc`                 | `v=DMARC1; p=none`                                                                              | DMARC (monitor only)    |
| CNAME | `protonmail._domainkey`  | `protonmail.domainkey.dfbmfynzstfl4efr7h3rkum4fw3qtv4cabee3oepmbnodbrx6i7ea.domains.proton.ch`  | DKIM                    |
| CNAME | `protonmail2._domainkey` | `protonmail2.domainkey.dfbmfynzstfl4efr7h3rkum4fw3qtv4cabee3oepmbnodbrx6i7ea.domains.proton.ch` | DKIM                    |
| CNAME | `protonmail3._domainkey` | `protonmail3.domainkey.dfbmfynzstfl4efr7h3rkum4fw3qtv4cabee3oepmbnodbrx6i7ea.domains.proton.ch` | DKIM                    |
| CNAME | `id`                     | `blinkingsquirrel3290.asuscomm.com`                                                             | Pocket ID on `librem`   |
| CNAME | `hs`                     | `blinkingsquirrel3290.asuscomm.com`                                                             | Headscale on `librem`   |

`id` and `hs` are the only `librem` services in public DNS (see
[homelab.md](homelab.md)). They point at the router's ASUS DDNS name, which
the router keeps updated with the home IP, so no DDNS updater runs here. The
other `*.dlpeterson.com` app names exist only in AdGuard Home and in the tailnet.

Cloudflare flattens the apex CNAME. Its answers are Netlify's load balancer
IPs, which vary by location and over time, so never hard-code them as A/AAAA
records. Cloudflare's import scan does exactly that, so fix it whenever you
re-import.

The Proton records are there for the `@dlpeterson.com` mailbox at Proton. No
accounts use that address today. The long-term email plan is still open.

## API token

`cloudflare-api-token` in `secrets/librem.yaml` is a **user** API token named
`librem-dns`. Its scope:

- permissions: Zone · DNS · Edit and Zone · Zone · Read
- zone: `dlpeterson.com` only
- no IP filter, because the home IP is dynamic
- no expiry

`librem` uses it for ACME DNS-01 certificates. If it leaks,
revoke it in Cloudflare (Profile → API Tokens), create a new one with the same
scope, and replace it with `sops secrets/librem.yaml`. Nothing else needs to
change, so there is no backup copy of it.

Check it without printing it:

```
{ printf 'Authorization: Bearer '
  sops -d --extract '["cloudflare-api-token"]' secrets/librem.yaml
  echo; } |
  curl -s -H @- https://api.cloudflare.com/client/v4/user/tokens/verify
```

## DNSSEC

Enabled on 2026-12-08. The DS record is at Namecheap: key tag 2371, algorithm
13, digest type 2. Validating resolvers (1.1.1.1, 8.8.8.8) set the `ad` flag on
answers for this zone.

To set it up again, turn it on in Cloudflare (DNS → Settings → DNSSEC). Then
add the DS record it shows at Namecheap (Domain → Advanced DNS → DNSSEC). Do
this only once
resolvers have dropped the old nameservers. The `.com` delegation TTL is 48 h.
If the DS record is added while some resolver still asks Namecheap, that
resolver gets unsigned answers, and validating resolvers return SERVFAIL for
the whole domain.

**Moving DNS hosting away from Cloudflare:** remove the DS record at Namecheap
first. Wait 48 h, then switch the nameservers.

## Checking records from the LAN

The router's DNS Director redirects all port-53 traffic to AdGuard Home on `pi4`
(see [router.md](router.md)). From any other LAN host, `dig @<server>` gets
AdGuard's recursive answer, not the named server's. `pi4` is exempt from the
redirect, so run authoritative or per-resolver checks there:

```
ssh root@192.168.50.234 \
  nix --extra-experimental-features "'nix-command flakes'" \
  shell nixpkgs#dig -c \
  dig +short @alla.ns.cloudflare.com MX dlpeterson.com
```
