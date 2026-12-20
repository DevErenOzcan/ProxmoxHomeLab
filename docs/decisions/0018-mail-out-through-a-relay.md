# 0018 - Mail out through a relay (Brevo)

**Status:** Accepted, 2026-12-20. Changes one part of
[0014](0014-mail-on-the-home-line.md): how mail leaves. Mail still arrives
straight on the home line.

## Context

0014 assumed the ISP would open outgoing TCP 25 once the line had a static
address. The line got one (176.43.7.67), but Superonline still drops
outgoing 25, and support says nothing is blocked:

- From the Proxmox host (not behind OPNsense) to portquiz.net, which listens
  on every port: 25 times out, 26, 465, 587 and 2525 connect.
- A TCP traceroute on 25 is answered by the router and by Superonline's
  92.44.100.1, then nothing; on 26 the next hops answer.
- The router's filters and forwards were read through: nothing touches
  outgoing 25. From mobile data the same test connects.

Incoming 25, 465, 587 and 993 work (router forwards to the firewall, the
firewall to the mail VM).

## Decision

Everything the mail server sends leaves through Brevo's SMTP relay,
`smtp-relay.brevo.com:587`, logged in, TLS required (Postfix `relayhost`).
The login sits on the data disk (`/var/mnt/mail/secrets/relay`), never in
git. The firewall lets the mail VM out on 587.

Brevo over Cloudflare Email Service: Cloudflare's free plan sends only to
verified addresses; Brevo's free plan sends 300 messages a day to anyone.

## Consequences

- Outgoing mail passes through Brevo, which sees it and can refuse it, and
  is capped at 300 a day on the free plan.
- SPF names Brevo (`include:spf.brevo.com`) besides the MX; Brevo has to
  know the domain (its own TXT and DKIM records), or it refuses our sender.
  Our own DKIM signature (rspamd, selector `mail`) stays on every message.
- The PTR of the home address no longer matters for sending.
- Forwarding mail we receive to another provider is not possible through
  the relay: Brevo sends only as our own domain, and a forward carries the
  original sender.
- If Superonline ever opens 25, removing `relayhost` sends directly again;
  the PTR (`mail.deverenozcan.com`) is then needed.
