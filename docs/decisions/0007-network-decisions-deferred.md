# 0007 - Exposure and network decisions deferred

**Status:** Open, 2026-12-06

## Context

The existing segments are kept: `vmbr0` home network, `vmbr1` LAN, `vmbr2`
DMZ, `vmbr3` LAB; all behind OPNsense, no way in from the DMZ and LAB, and
neighbours unable to see each other. The rewrite added no inbound traffic.

## Open questions

1. **Exposure:** will apps be reachable from the internet? Cloudflare Tunnel,
   a port forward on the home router, or VPN only?
2. **Mail:** SMTP (25) does not go through a tunnel, and home ISPs often
   block it. A port forward, or a relay outside?
3. ~~**Remote access:** WireGuard on OPNsense, or Tailscale?~~ Decided in
   [0011](0011-remote-access-wireguard.md): WireGuard on OPNsense.
4. **Desktop → centos-podman:** the desktop is on the home network,
   centos-podman in the DMZ;
   today the firewall blocks the home network from entering the DMZ. SSH and
   testing the apps from inside need a rule.
5. **DNS:** app names resolving straight to Caddy from inside (split-horizon)?
6. **DMZ egress:** every port, or only 443/53/123?
7. ~~**OPNsense configuration as code:** the old Ansible role (`57eef97`), or a
   Terraform provider?~~ Decided in [0009](0009-firewall-automated-install.md):
   `config.xml` at first boot, then the Ansible role over the API.
8. **Network map:** generated from `config/homelab.yml` and checked in CI.

Each becomes its own decision record once settled.
