# 0007 - Exposure and network decisions deferred

**Status:** Open, 2026-12-06

## Context

The existing segments are kept: `vmbr0` home network, `vmbr1` LAN, `vmbr2`
DMZ, `vmbr3` LAB (renumbered by [0013](0013-network-model-2026-12.md)); all behind OPNsense, no way in from the DMZ and LAB, and
neighbours unable to see each other. The rewrite added no inbound traffic.

## Open questions

1. **Exposure:** will apps be reachable from the internet? Cloudflare Tunnel,
   a port forward on the home router, or VPN only?
2. ~~**Mail:** SMTP (25) does not go through a tunnel, and home ISPs often
   block it. A port forward, or a relay outside?~~ Decided in
   [0014](0014-mail-on-the-home-line.md): a port forward to our own server.
3. ~~**Remote access:** WireGuard on OPNsense, or Tailscale?~~ Decided in
   [0011](0011-remote-access-wireguard.md): WireGuard on OPNsense.
4. ~~**Desktop → centos-podman:**~~ Settled by
   [0012](0012-desktop-in-lan.md): the desktop moves into the LAN segment,
   which may reach the DMZ.
5. **DNS:** app names resolving straight to Caddy from inside (split-horizon)?
   The guests' resolver is settled by [0013](0013-network-model-2026-12.md):
   Unbound on the firewall.
6. ~~**DMZ egress:** every port, or only 443/53/123?~~ None for now
   ([0013](0013-network-model-2026-12.md)); the mail server alone gets 25,
   443 and NTP ([0014](0014-mail-on-the-home-line.md)).
7. ~~**OPNsense configuration as code:** the old Ansible role (`57eef97`), or a
   Terraform provider?~~ Decided in [0009](0009-firewall-automated-install.md):
   `config.xml` at first boot, then the Ansible role over the API.
8. **Network map:** generated from `terraform/config/homelab.yml` and checked in CI.

Each becomes its own decision record once settled.
