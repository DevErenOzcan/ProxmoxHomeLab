# mail image (CentOS Stream 10 + Postfix, Dovecot, rspamd)

> **Code:** [`bootc/mail/`](../../bootc/mail). Paths and commands below are relative to it.

The operating system of `mail` (VM 120, DMZ, `10.10.20.20`): deverenozcan.com's
mail server ([docs/decisions/0014](../decisions/0014-mail-on-the-home-line.md)).

| Port | What | Who |
|---|---|---|
| 25 | SMTP: other servers deliver here, only for our own addresses | the internet |
| 465 | submission over TLS, login required | our clients |
| 587 | submission with STARTTLS, login required | our clients |
| 993 | IMAP over TLS | our clients |
| 22 | SSH | the LAN segment (the desktop) |

Logins are full addresses (`eren.ozcan@deverenozcan.com`). A logged-in user may
send only as their own address and the aliases mapped to them, in the
envelope (Postfix) and in `From:`/`Sender:` (rspamd).

## What is where

| What | Where | From |
|---|---|---|
| Postfix, Dovecot, rspamd settings | the image (`files/`) | git |
| mailboxes and aliases (which addresses exist) | `files/etc/postfix/homelab/` | git |
| mail | `/var/mnt/mail/vmail/<domain>/<user>/Maildir` | data disk |
| passwords | `/var/mnt/mail/users` | data disk, `mail-user passwd` |
| DKIM private key | `/var/mnt/mail/dkim/deverenozcan.com.mail.key` | data disk, made on first boot |
| certificate | `/var/mnt/mail/tls/` (Let's Encrypt in `letsencrypt/`) | data disk, certbot |
| Cloudflare API token | `/var/mnt/mail/secrets/cloudflare.ini` | data disk, put by hand |
| relay login (Brevo, docs/decisions/0018) | `/var/mnt/mail/secrets/relay` | data disk, put by hand |
| webmail database and key | `/var/mnt/mail/roundcube/` | data disk, made on first boot |

`mail-setup.service` prepares the disk on every boot: directories,
SELinux labels, the DKIM key the first time, a self-signed certificate until
Let's Encrypt has issued one. Postfix, Dovecot and rspamd start only after it,
and only with the data disk mounted: mail never lands on the OS disk.

| File | What it does |
|---|---|
| `Containerfile` | packages, Postfix's settings and submission ports, SELinux labels |
| `files/etc/postfix/homelab/main.cf` | Postfix: domain, mailboxes, TLS, restrictions, rspamd |
| `files/etc/postfix/homelab/{mailboxes,aliases,senders}` | the addresses |
| `files/etc/dovecot/local.conf` | IMAP, LMTP delivery, SASL for Postfix, Sieve |
| `files/etc/rspamd/local.d/` | milter, DKIM signing, scores, headers, valkey |
| `files/etc/rspamd/rspamd.local.lua` | `From:` must be the sender's own address |
| `files/usr/share/homelab/sieve/spam-to-junk.sieve` | `X-Spam: Yes` goes to Junk |
| `files/usr/libexec/mail-setup` | prepares the data disk on every boot |
| `files/usr/lib/systemd/system/mail-cert.*` | certbot twice a day, DNS-01 through Cloudflare |
| `files/usr/bin/mail-user` | passwords |
| `files/etc/roundcubemail/config.inc.php`, `files/etc/nginx/conf.d/webmail.conf` | the webmail, https://mail.deverenozcan.com from the LAN (docs/decisions/0019) |
| `files/etc/firewalld/zones/public.xml` | mail ports for all, SSH and the webmail from the LAN |

## First boot

After `terraform apply` in [`terraform/stacks/40-mail`](../terraform/40-mail.md),
from the desktop:

```bash
ssh admin@10.10.20.20

# 1. The DKIM key's public half, for terraform/config/homelab.yml -> mail.dkim_public_key
sudo cat /var/mnt/mail/dkim/deverenozcan.com.mail.pub

# 2. A password for each mailbox
sudo mail-user passwd eren.ozcan@deverenozcan.com
sudo mail-user list

# 3. The Cloudflare token for the certificate (Zone / DNS / Edit, this zone
#    only), then the first certificate
sudo install -m 0600 /dev/stdin /var/mnt/mail/secrets/cloudflare.ini <<< "dns_cloudflare_api_token = <token>"
sudo systemctl start mail-cert.service
journalctl -u mail-cert -e
```

Then `terraform apply` in [`terraform/stacks/90-dns`](../terraform/90-dns.md)
with the DKIM key and the public address in `terraform/config/homelab.yml`.

## Adding an address

A mailbox: a line in `files/etc/postfix/homelab/mailboxes`, then CI, `sudo
bootc upgrade`, reboot, and `sudo mail-user passwd <address>`. An alias: a
line in `aliases` (and in `senders` if its owner should send as it). Mailbox
folders appear with the first message.

## Looking at it

```bash
journalctl -u postfix -u dovecot -u rspamd -f
sudo postqueue -p                # what waits to go out
sudo postqueue -f                # try again now
sudo doveadm mailbox status -u eren.ozcan@deverenozcan.com all INBOX
sudo rspamc stat
```

rspamd's web UI listens on the VM only: `ssh -L 11334:127.0.0.1:11334
admin@10.10.20.20`, then <http://localhost:11334> (it asks for a password
only once one is set with `rspamadm pw` in `local.d/worker-controller.inc`).

## Tested

Built locally and run under systemd in a container (no VM, no internet):
delivery on 25 to a mailbox and an alias, unknown recipient refused (550),
relaying refused (554), GTUBE refused, no login offered on 25 or before TLS
on 587, login and sending on 587 and 465, DKIM signature on sent mail,
another envelope sender refused (553), a forged `From:` refused, spam filed
into Junk, IMAP login with the right password only. Not tested: anything
that needs the internet (Let's Encrypt, delivery to other servers).

## Package renamed (2026-12-17)

The image used to be published as `ghcr.io/deverenozcan/homelab-mail`, and for
a few hours on 2026-12-17 as `centos-bootc-mail-server`; it is now
`ghcr.io/deverenozcan/centos-bootc-mail`. No mail VM existed
before the rename, so none needs a `bootc switch`: a new VM is made from the
new name's qcow2 (terraform/stacks/40-mail).
