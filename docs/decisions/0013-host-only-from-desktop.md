# 0013 - Only the desktop manages the Proxmox host

**Status:** Accepted, 2026-12-08. Written, not yet applied.

## Context

After [0012](0012-desktop-in-lan.md) every machine in the LAN segment
reached the host (`192.168.1.200`) through the firewall, as its WAN address,
and so did every VPN device (SSH and the web UI,
[0011](0011-remote-access-wireguard.md)). Any guest that is compromised, or
any device with a tunnel, was one password away from the hypervisor.

## Decision

The desktop (`10.10.10.11`) is the only guest that reaches the host.

- LAN rules: the desktop to the host first, then a logged block of the rest
  of the LAN to the host, then "LAN may reach anything". DMZ and LAB were
  already kept off the home network.
- The VPN reaches nothing in `192.168.0.0/16`; the host exception and its
  source NAT are removed. A VPN device reaches the desktop (SSH, RDP) and
  goes on to the host from there: `ssh -J ubuntu@10.10.10.11 root@192.168.1.200`.
- Everything from the LAN arrives at the host as `192.168.1.201`, so the
  host cannot tell the desktop from another guest; the firewall is where
  this is decided. The host's own firewall (`pve_firewall`, off for now)
  admits `.201` alone.

**No separate VLAN.** A management segment would also be routed through the
firewall, which would decide the same thing with the same rules; it adds a
bridge and an address on the host for no gain in who may reach it.

## Consequences

- With VM 100 down, the desktop has no network and nothing reaches the host
  through the firewall. The way in is then the home network (while
  `pve_firewall` is off) or the laptop's own keyboard. If that is not
  enough, the next step is a second NIC on the desktop on a bridge that only
  the host and the desktop share (no firewall in between); that, not a VLAN
  behind the firewall, is what would remove the dependency.
- Devices on the home network still reach the host directly on `vmbr0`,
  without crossing the firewall. Turning `pve_firewall` on
  (`bootstrap/proxmox-host`, "The host's firewall") closes that too, and
  then the desktop really is the only way in.
- The firewall's own shell can reach the host. Whoever can log in to the
  firewall (from the LAN or the VPN) can go on from there; its SSH takes a
  key only.
