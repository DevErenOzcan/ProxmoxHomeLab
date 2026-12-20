# 0013 - Network model, December 2026: MGMT segment, VPN to the desktop only, closed DMZ

**Status:** Accepted, 2026-12-10. Supersedes [0011](0011-remote-access-wireguard.md)
for what the VPN reaches; closes questions 6 and the DNS part of 5 in
[0007](0007-network-decisions-deferred.md) for now.
`centos-podman` has since moved to the LAN and the DMZ holds the mail server
only ([0017](0017-runner-on-the-phone-apps-in-the-lan.md)).

The picture is [docs/network/network-map-2026-12.html](../network/network-map-2026-12.html).

## Decision

- **Bridges:** `vmbr1` MGMT `10.10.1.0/24` (new; OPNsense `opt3`, the host
  `10.10.1.2`), `vmbr2` LAN `10.10.10.0/24` (`lan`), `vmbr3` DMZ
  `10.10.20.0/24` (`opt1`). LAB (`opt2`, `10.10.30.0/24`) is removed and
  `opt2` is not reused. The host routes `10.10.0.0/16` through `10.10.1.1`;
  its default gateway stays the home router.
- **Home network → host and firewall GUI:** every home device reaches the
  host (`192.168.1.200`, on `vmbr0`) and the GUI (`192.168.1.201`, WAN 20).
  This is also the way in when OPNsense is down.
- **VPN:** a full tunnel (`AllowedIPs = 0.0.0.0/0`, a public DNS server on the
  device), moved to `10.10.30.0/24`. From it, only the desktop (SSH, RDP) and
  the internet through home (VPN 20 and a source NAT on WAN). The DMZ apps
  are reached through the desktop.
- **DMZ: nothing in, nothing out.** No port forward and no egress, updates
  included. DNS to the firewall (DMZ 10) is the only rule.
- **DNS:** LAN and DMZ guests ask Unbound on the firewall (LAN 50, DMZ 10).
- **No host firewall:** the `pve_firewall` role is removed. As long as the
  host is reachable from home, anything can be fixed from there, and the
  firewall can be rebuilt from scratch. `guest_isolation` stays (DMZ, now
  `vmbr3`, firewall port `tap100i3`).
- **Deskflow from home (added 2026-12-10):** WAN 30 lets the home network
  reach the desktop on TCP 24800 only, so a home computer (the work laptop)
  can share its keyboard and mouse with it. Nothing else of the LAN is open to
  the home network. The home device needs a route to `10.10.0.0/16` via
  `192.168.1.201`.
- **Anti-lockout off** (`noantilockout` in `config.xml`): on the LAN only the
  desktop reaches the GUI (LAN 10); the home network keeps WAN 20.

## Consequences

- Renumbering the bridges moves every guest's NIC and changes OPNsense's
  interface assignment, which the API cannot write: the firewall is rebuilt
  from a new `config.xml` (stacks/15-firewall/README.md). Its API key and the
  WireGuard key pair are kept, so no device has to change its server key.
- `bootc upgrade` and podman auto-update ([0003](0003-apps-podman-quadlet.md))
  cannot reach `ghcr.io` from the DMZ. An update needs a temporary egress
  rule while it runs, a registry the DMZ can reach, or a new VM from a fresh
  qcow2. Both directions of the DMZ are revisited with the mail setup.
- From the home network the desktop is not reachable at all; away or at home,
  the way to it is the VPN.
- `ansibleguy.opnsense.nat_source` cannot read 26.7's source NAT API; the role
  writes source NAT with `uri`.
