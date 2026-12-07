# 0012 - The desktop lives in the LAN segment

**Status:** Accepted, 2026-12-08. Written, not yet applied.

## Context

The desktop (VM 102, the workstation and the controller) sat on the home
network (`192.168.1.202`), outside the firewall, so that it reached the host
and the firewall directly. That left it beside every other device in the
house, let it reach the host past the firewall, and kept it out of the DMZ
(question 4 of [0007](0007-network-decisions-deferred.md)).

## Decision

The desktop moves into the LAN segment (`vmbr1`, `10.10.10.0/24`) at
`10.10.10.11`, the address it had before the rewrite. Gateway and DNS are the
firewall (`10.10.10.1`).

- The LAN may reach anything, so the desktop reaches the host, the firewall's
  API and the DMZ through the firewall; the host sees it as the firewall's
  WAN address (`192.168.1.201`).
- The host firewall's management set (`pve_firewall`) is that one address;
  the desktop's own entry is gone.
- centos-podman lets SSH in from the LAN segment; the desktop's own rule is
  gone.

## Consequences

- With VM 100 down, the desktop has no network: no internet, no host, no
  firewall API. A change that stops or replaces the firewall VM is applied
  from the host (or another machine on the home network), not from the
  desktop, as building from nothing already is.
- Moving it is an outage of the controller itself: the NIC changes bridge
  and the new image sets the new address. Done from the host's console or
  another machine, not from the desktop (see stacks/20-desktop/README.md).
- The home network does not reach the desktop, or anything else in a
  10.10.x segment: of the homelab it reaches only the host and the
  firewall. The LAN, the desktop with it, reaches the host through the
  firewall. To get at the desktop from elsewhere, use the VPN.
