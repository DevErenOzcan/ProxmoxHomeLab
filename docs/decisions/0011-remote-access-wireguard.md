# 0011 - Remote access: WireGuard on the firewall

**Status:** Accepted, 2026-12-07; amended the same day (see *Amendment*).
Written, not yet applied: the first run waits for access to the home network.

## Context

Away from home, nothing in the homelab can be reached: not the Proxmox host
(`192.168.1.200`), not the controller (`192.168.1.202`). On 2026-12-07 this
meant a laptop's SSH key could not be added to the host until the next time
at home. Question 3 of [0007](0007-network-decisions-deferred.md).

Two ways were weighed:

- **Tailscale on the Proxmox host**, as a subnet router for the home network.
  No port forward, works behind CGNAT, and stays up when the firewall VM is
  down. But it needs a third-party account and coordination server, and puts
  a second way in on the host itself, beside the firewall.
- **WireGuard on OPNsense.** Everything stays in this repository and on our
  own machines, and every packet from outside crosses the firewall and its
  rules like any other. But the home router has to forward a UDP port, the
  line needs a public IPv4 address (not CGNAT), and when VM 100 is down there
  is no way in.

## Decision

WireGuard on the firewall, as a road-warrior tunnel:

- One instance, `homelab`, on UDP `51820`, tunnel `10.10.40.0/24`, the
  firewall at `10.10.40.1`; settings in `config/homelab.yml`,
  `remote_access.wireguard`.
- Every device is a peer with its own key pair and one `/32` in the tunnel.
  Only its public key is in git; the private key never leaves the device.
- The instance's own key pair is made by the firewall's generator the first
  time and kept on the controller beside `api.env`
  (`stacks/15-firewall/.generated/wireguard-server.json`), so a rebuilt
  firewall comes back with the same key and no device needs a new config.
- Through the tunnel a device reaches what the home network reaches: the
  firewall, the home network, the LAN segment. Not the DMZ or LAB.
- Traffic to the home network leaves the WAN leg source-NATed to the
  firewall's address: the devices there answer through the home router,
  which does not know the tunnel.
- All of it is written over the API by `stacks/15-firewall/opnsense`, like
  the other rules. The port forward on the home router is the one step
  outside the repository.

## Consequences

- A down firewall VM means no remote access. Getting into the host from
  outside then needs someone at home.
- If the ISP puts the line behind CGNAT, this does not work at all; check
  before relying on it (`stacks/15-firewall/README.md`, "Remote access").
- The home's public address can change. Until a DDNS name exists, a device's
  `Endpoint` has to be updated by hand when it does.
- Coming in through the tunnel, the Proxmox host sees the firewall's WAN
  address (`192.168.1.201`), which is already in the host firewall's
  management set: no change there.
- Not tried on a real OPNsense yet. The API calls and modules exist in the
  collection version pinned in `requirements.yml`; the first real run is
  `--check --diff` first, as always.

## Amendment, 2026-12-07: only the 10.10.x segments

*The host exception below was withdrawn on 2026-12-08 by
[0013](0013-host-only-from-desktop.md): the tunnel reaches nothing in
`192.168.0.0/16`, and the host is managed through the desktop.*

The tunnel no longer reaches the home network (`192.168.0.0/16`), except
the Proxmox host's SSH and web UI. A device in it
reaches the firewall on its `10.10.x` addresses (`10.10.40.1`, the segment
gateways) and the internal segments, `10.10.0.0/16`: LAN, DMZ and LAB. Not
the home network, and not the firewall's WAN address.

- VPN rules: TCP 22 and 8006 to the Proxmox host (`PVE_HOST`,
  `192.168.1.200`) first, then a logged block to `HOME_NETS`
  (`192.168.0.0/16`), then the firewall, then `LAB_NETS`, then block
  everything else.
- The host has no address on a 10.10.x segment (vmbr1-3 have none, on
  purpose), and remote SSH to it was the reason for the tunnel; so it is the
  one exception, rather than giving it a management address on a segment.
- Source NAT on the WAN leg now covers the host alone.
- A device's `AllowedIPs` is `10.10.0.0/16, 192.168.1.200/32`.
- The desktop (`192.168.1.202`) and the rest of the home network are not
  reachable through the tunnel.
