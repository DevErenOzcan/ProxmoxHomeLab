# DNS

One domain, `deverenozcan.com`, and two places that answer for it. What only the
lab needs is on the firewall and never in Cloudflare:

| Who asks | Who answers | Where it is written |
|---|---|---|
| machines in the lab | Unbound on the firewall; what it does not know it asks the home router | [`16-firewall-rules/services.tf`](../terraform/stacks/16-firewall-rules/services.tf) |
| the internet | Cloudflare | by hand in Cloudflare's dashboard, copied below |

`mail.deverenozcan.com` is in both: inside it is the VM's address, outside the
home line's.

## Names in the lab

| Name | Address | What |
|---|---|---|
| `forgejo.deverenozcan.com` | `10.10.10.30` | Forgejo's web page and registry, through Traefik |
| `pve.deverenozcan.com` | `10.10.10.30` | Proxmox, through Traefik, for the desktop only |
| `fw.deverenozcan.com` | `10.10.10.30` | OPNsense, through Traefik, for the desktop only |
| `git.deverenozcan.com` | `10.10.10.20` | git over SSH, straight to Forgejo on the phone |
| `mail.deverenozcan.com` | `10.10.20.20` | the mail server and its webmail |
| `desktop.deverenozcan.com` | `10.10.10.11` | the desktop |
| `podman.deverenozcan.com` | `10.10.10.30` | centos-podman, the machine itself |

- **A new page:** its route in
  [`routes.yml`](../bootc/centos-podman/files/etc/traefik/routes.yml) and its name
  in `web_names` in `services.tf`. A machine's own name goes in `machine_names`.
- **A device finds them only if it asks the firewall.** One that asks the home
  router or a public DNS server (a browser's "secure DNS" does) gets no answer.
- **The certificate** for all the pages is Traefik's, `*.deverenozcan.com` from
  Let's Encrypt, which checks a TXT record in Cloudflare
  ([0024](decisions/0024-traefik-on-centos-podman.md)).
- **A name opens nothing:** who may reach what is the firewall's rules.
- **Unbound's own records for the firewall are off** (`services.tf`): they
  gave `fw` the address of every interface, and a machine may reach only one.

## Public records

Cloudflare holds the real ones. This list is for putting them back by hand;
change it together with the dashboard
([why not Terraform](decisions/0022-public-dns-by-hand.md)). As of 2026-12-26,
all with "DNS only" (Cloudflare's proxy carries no mail) and a TTL of 1 hour:

| Name | Type | Content | For |
|---|---|---|---|
| `mail` | A | `176.43.7.67` | the home line's static address |
| `@` | TXT | `v=spf1 mx include:spf.brevo.com -all` | SPF: the MX and Brevo may send, nobody else |
| `mail._domainkey` | TXT | the key below | DKIM, selector `mail`: rspamd on the mail server signs |
| `_dmarc` | TXT | `v=DMARC1; p=none; rua=mailto:dmarc@deverenozcan.com; adkim=s; aspf=s` | DMARC: only reports for now |
| `@` | TXT | `brevo-code:7f4b8e9922511e22cb18788ece0bcf83` | proves the domain to Brevo |
| `brevo1._domainkey` | CNAME | `b1.deverenozcan-com.dkim.brevo.com` | Brevo's DKIM |
| `brevo2._domainkey` | CNAME | `b2.deverenozcan-com.dkim.brevo.com` | Brevo's DKIM |

The DKIM key is the public half; the VM shows it with
`sudo cat /var/mnt/mail/dkim/deverenozcan.com.mail.pub`:

```text
v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAklRG25/3vC9U3iBylbgXVms2W9d5LD7J4PgK0yGG5YtPcmGVB5NZ1lxaiX4wUVhfzPnvsaVCyUXWd1StkUoBpBY1yyYJXZ8pqTL9K0wZn1JsEMRBoF40ilnuVvZOTMWyKmIuNQPu2LoRUIA9TusfkmTP0Qt9DQjSrIRHenOgm8tGB/QOp3PWSiEUiKEQbFQ0BBWyVBR5zpR6mIV6QR1szJJ+uNGgmqiKehXtsiWZv2+Jqq+qNbAZzIkpQra2zX7IUkvLHNszr6rhsYZYyO7bz6m6rWJ69OarVx3j0GBrJA0HCi5NBxOebuRXMAwur5yGieZOBBpAV8jchcshkzuPswIDAQAB
```

The three MX records (`route1`-`route3.mx.cloudflare.net`) belong to
Cloudflare Email Routing, which made them.

## Changes that may come

- **A new home address:** the `mail` A record.
- **Receiving mail on our own server** (after the ISP's part,
  [0014](decisions/0014-mail-on-the-home-line.md#what-only-the-isp-can-give-outside-this-repository)):
  add an MX record `@` → `mail.deverenozcan.com`, priority 10, then turn
  Email Routing off, which takes its MX records with it.
- **A second SPF or DMARC record is an error** to every receiver: edit the one
  that is there.

The mail server and Traefik each keep a Cloudflare token of their own, for
their certificates ([bootc/mail](bootc/mail.md#first-boot),
[bootc/centos-podman](bootc/centos-podman.md#first-boot)). The reverse DNS (PTR) of the home
address is the ISP's to set.
