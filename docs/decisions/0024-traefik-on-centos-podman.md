# 0024 - Traefik on centos-podman, one certificate for the lab's names

**Status:** Not done, dropped on 2026-12-26 before it was applied: too much
work to spare one person a browser warning. Two parts of it stay:
`runner.deverenozcan.com` is gone, everything of Forgejo is
`forgejo.deverenozcan.com`, straight to the phone (no `git` name); and
`centos-podman` has 4 GB of RAM.

## Context

Forgejo, Proxmox and OPNsense each had a certificate they signed themselves, so
browsers warned on all three. Let's Encrypt signs the lab's names without a
public address, but putting its certificate on each machine means a pipeline
that does it again every few months. OPNsense makes it worst: every
intermediate certificate has to be added on its own and the web UI restarted.

## Decision

- **Traefik is the lab's one web entrance**, on `centos-podman` in Caddy's
  place. It holds one certificate, `*.deverenozcan.com`, and renews it itself
  through a TXT record in Cloudflare. Caddy would have needed an image of our
  own for that.
- **`forgejo`, `pve` and `fw` lead to it**, without port numbers. `pve` and `fw`
  answer the desktop only, as the firewall's rules did before.
- **`runner.deverenozcan.com` is gone.** The web page and the registry are
  `forgejo.deverenozcan.com`; git over SSH is `git.deverenozcan.com`, straight to
  the phone.
- **The phone takes Forgejo's name for itself** (`/etc/hosts`): the pipelines do
  not need the VM they may have to repair.
- The VM has 4 GB of RAM instead of 2.
- The mail server keeps its own certificate: it is in the DMZ and needs one
  for SMTP and IMAP too.

## Consequences

- With the VM off, those three names do not open. By address they do:
  `https://10.10.10.20`, `https://10.10.1.2:8006`, `https://10.10.10.1`, with the
  old warning.
- The VM may now reach the web UIs of the host and the firewall. Passwords
  typed there pass through it, and an app that breaks out of its container
  could try them: another reason that nothing facing the internet runs there.
- The VM holds a Cloudflare token that can change the zone's records. Forgejo
  still holds none ([0022](0022-public-dns-by-hand.md)).
- The VM pulls its own OS image through Traefik. If that is broken, `bootc
  rollback` is the way back.
