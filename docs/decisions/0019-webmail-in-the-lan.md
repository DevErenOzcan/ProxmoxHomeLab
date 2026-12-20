# 0019 - Webmail (Roundcube) on the mail server, from the LAN only

**Status:** Accepted, 2026-12-20. Adds to [0014](0014-mail-on-the-home-line.md).

## Context

Mail is read with IMAP clients; a browser UI was wanted too, at
`mail.deverenozcan.com`. Two questions: where it runs, and who reaches it.

That name is the mail server's: the MX target, the certificate, HELO. Inside,
OPNsense already answers it with the mail VM's address (10.10.20.20);
outside, it is the home line's address, DNS only. Cloudflare's proxy (and so
Zero Trust Access in front of a Tunnel) carries HTTP only, so the same name
cannot be both the mail server and a tunnel.

## Decision

Roundcube (EPEL's package) on the mail VM itself, behind nginx and php-fpm,
on 443 with the mail server's Let's Encrypt certificate. It logs in to
Dovecot (993) and Postfix's submission (465) on the same VM as the user.
Its database (SQLite) and key live on the data disk.

Reachable from the LAN only: firewalld on the VM and an OPNsense rule let the
LAN segment in on 443; the home router forwards no 443.

## Consequences

- From outside, the webmail needs the VPN (and a VPN rule for 443, not made
  yet). A public way in, if ever wanted, gets its own name (e.g.
  `webmail.deverenozcan.com`) behind a Cloudflare Tunnel and Access, with
  cloudflared in the LAN.
- About 100 MB more RAM on the mail VM (1.5 GB).
- A Roundcube update is an image update (EPEL); mail-setup brings the
  database schema up to date on every boot.
