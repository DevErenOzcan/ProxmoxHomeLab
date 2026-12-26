# terraform/stacks/16-firewall-rules - what OPNsense does

> **Code:** [`terraform/stacks/16-firewall-rules/`](../../terraform/stacks/16-firewall-rules). Paths and commands below are relative to it.

Aliases, firewall rules, NAT, WireGuard, DNS and DHCP of the firewall VM
([`15-firewall`](15-firewall.md)), over its API, from Forgejo
([how](../pipelines.md#terraform-plan-and-apply),
[why](../decisions/0023-firewall-rules-from-forgejo.md)). The picture is
[docs/network/network-map-2026-12.html](../network/network-map-2026-12.html).

**An apply is live at once**, and a wrong rule can cut the desktop off. The way
back in is the home network: `https://192.168.1.201` from any device there
(`wan_admin` in `rules.tf`, and the two rules `config.xml` brings).

Before a change that matters, save the configuration: System > Configuration >
Backups on the firewall.

A rule made by hand on the firewall is not in the state, so no plan shows or
removes it. Compare Firewall > Rules with `rules.tf` now and then.

## The API key

It belongs to OPNsense's user `terraform` (System > Access > Users), not to
root, and is in Forgejo as the secrets `OPNSENSE_API_KEY` and
`OPNSENSE_API_SECRET`. The user has only the pages this stack writes:

- Firewall: Alias: Edit; Rules [new]; NAT: Source NAT; NAT: Destination NAT
- Services: Unbound; Dnsmasq DNS/DHCP: Settings; QEMU Guest Agent
- VPN: WireGuard: Configuration

It cannot install plugins, so `os-qemu-guest-agent` has to be there already.

## On a new firewall

1. The user, its pages and its key, as above.
2. A rule that lets the phone (`10.10.10.20`) reach `10.10.10.1` on TCP 443,
   by hand under Firewall > Rules: without it the pipeline cannot reach the
   API to make its own (`lan_runner_firewall`). Remove the one made by hand
   after the first apply.
3. An empty state on the phone, with the two settings pages that always
   exist taken over:
   `terraform import opnsense_wireguard_settings.this wireguard_settings` and
   `terraform import opnsense_dnsmasq_settings.this dnsmasq_settings`.
4. terraform-apply for this stack.
