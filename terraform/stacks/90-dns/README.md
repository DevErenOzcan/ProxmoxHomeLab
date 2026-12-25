# terraform/stacks/90-dns - deverenozcan.com's public DNS

The DNS records this repository's machines need, on Cloudflare. Anything else
in the zone is left alone. For now: the mail server's
([docs/decisions/0014](../../../docs/decisions/0014-mail-on-the-home-line.md)).

| Record | Value | From `terraform/config/homelab.yml` |
|---|---|---|
| `mail.deverenozcan.com` A | the home line's public address | `mail.public_address` (skipped while empty) |
| `deverenozcan.com` MX 10 | `mail.deverenozcan.com` | skipped with the A record |
| `deverenozcan.com` TXT | `v=spf1 mx -all` | |
| `mail._domainkey` TXT | DKIM public key | `mail.dkim_public_key` (skipped while empty) |
| `_dmarc` TXT | DMARC policy, reports to `dmarc@` | `mail.dmarc` |

The PTR (reverse DNS) of the public address is not here: only the ISP can set
it.

## Running it

An API token from Cloudflare (My Profile → API Tokens → Create Token, "Edit
zone DNS" template, this zone only), from the environment:

```bash
read -rs CLOUDFLARE_API_TOKEN && export CLOUDFLARE_API_TOKEN
terraform init
terraform plan
```

The first `terraform init` writes `.terraform.lock.hcl`; commit it.

**Before the first apply**, look at the zone in Cloudflare's dashboard: an MX,
SPF (`v=spf1 ...`) or `_dmarc` record already there would end up next to
the new one (two SPF records are an error to every receiver). Delete it, or
take it over with `terraform import`, first.
