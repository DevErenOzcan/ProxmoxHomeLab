# 0014 - Mail: our own server, straight on the home line

**Status:** Accepted, 2026-12-16. Answers questions 2 and 6 of
[0007](0007-network-decisions-deferred.md) for mail, and opens the DMZ of
[0013](0013-network-model-2026-12.md) for one VM. DNS as code: superseded by
[0022](0022-public-dns-by-hand.md).

## Context

deverenozcan.com's mail should be ours: open-source software on our own
machine, mailboxes on our own disk. Mail is the one service a tunnel cannot
carry: other servers deliver to whatever the MX record names, on TCP 25, and
judge the sender by the address it connects from.

Three ways were weighed:

- **Cloudflare Email Routing in, an SMTP relay service out.** No open port,
  works behind CGNAT and a blocked 25. But every message passes through two
  companies, Email Routing has its own limits, and the relay sees and can
  refuse what we send.
- **A small VPS as MX and outgoing relay**, forwarding to home over
  WireGuard. Static address, open 25, its own PTR; all open source. But one
  more machine, outside this repository's host, paid monthly.
- **Straight on the home line.** The home router forwards the mail ports to
  the firewall, the firewall to the mail VM; the VM delivers outgoing mail
  itself. Nothing in between; everything in this repository. But it needs
  what only the ISP can give.

## Decision

Straight on the home line.

- **The VM:** `mail`, VM 120, CentOS Stream 10 bootc (`bootc/mail`), in the
  DMZ at `10.10.20.20`, 2 cores, 2 GB RAM (`terraform/stacks/40-mail`). Postfix for
  SMTP, Dovecot for IMAP, delivery and passwords, rspamd for spam and DKIM,
  valkey for rspamd's state, certbot for the certificate.
- **State on its own data disk** `mail` ([0004](0004-independent-data-disks.md)):
  mailboxes, passwords, the DKIM key, the certificate, the Cloudflare token.
  Backed up nightly ([0005](0005-backup-layout.md)).
- **Addresses in git, passwords not:** which mailboxes and aliases exist is in
  the image (`bootc/mail/files/etc/postfix/homelab/`); passwords are set on
  the VM (`mail-user passwd`) and stay on the data disk.
- **In:** the home router forwards TCP 25, 465, 587, 993 to the firewall's
  WAN address; port forwards on the firewall send them to the VM, and WAN 40
  lets them through. Nothing else of the lab opens to the internet.
- **Out:** DMZ 20 lets the mail VM (only it) reach the internet on 25 and
  443, DMZ 30 on NTP. The other DMZ guests stay closed.
- **Clients:** at home the desktop reaches the VM directly (LAN 30, and
  Unbound answers `mail.deverenozcan.com` with the inside address); away,
  phones and laptops use the public address on 465/587/993.
- **Certificate:** Let's Encrypt, proven with a DNS record through
  Cloudflare's API (DNS-01), so port 80 stays shut.
- **DNS** as code in `terraform/stacks/90-dns` (Cloudflare): A, MX, SPF (`mx -all`),
  DKIM (selector `mail`), DMARC, from `terraform/config/homelab.yml` → `mail`.

## What only the ISP can give (outside this repository)

1. **A static public IPv4**, not CGNAT. The MX and SPF name one address.
2. **Port 25 open both ways.** Home lines usually have it blocked.
3. **Reverse DNS (PTR)** for that address: `mail.deverenozcan.com`. Without
   it Gmail and Outlook refuse or junk our mail.
4. **The address off the "dynamic/residential" blocklists** (Spamhaus PBL):
   once the address is static with a proper PTR, it can be removed at
   spamhaus.org; the ISP may have to declare it static.

`terraform/stacks/40-mail/scripts/check-reachability.sh` checks 1-3 from the desktop.

## Consequences

- Until the ISP steps are done, mail cannot work, however right the code is.
  The VM and everything inside can be built and tested before.
- The home router becomes part of the mail path: its port forwards are a
  manual step, like WireGuard's.
- A compromised mail server is in the DMZ: it reaches the internet on 25 and
  443 and nothing in the lab (guest isolation, the DMZ rules).
- Deliverability is ours to look after: DMARC reports come to `dmarc@`;
  tighten `p=none` to `quarantine` once they show only our server.
- If the line goes down, other servers keep our mail in their queues
  (usually for days) and deliver when it is back. There is no backup MX.
- If the ISP will not give a static address or open 25, the fallback is the
  VPS relay above; only the DNS records and the firewall's two mail rules
  change, not the VM.
