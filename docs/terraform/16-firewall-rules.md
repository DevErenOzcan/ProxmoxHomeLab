# terraform/stacks/16-firewall-rules - what OPNsense does

> **Code:** [`terraform/stacks/16-firewall-rules/`](../../terraform/stacks/16-firewall-rules). Paths and commands below are relative to it.

Aliases, firewall rules, NAT, WireGuard, DNS and DHCP of the firewall VM
([`15-firewall`](15-firewall.md)), over its API. The picture is
[docs/network/network-map-2026-12.html](../network/network-map-2026-12.html).

```bash
set -a; . .generated/api.env; set +a
export TF_VAR_wireguard_key="$(cat .generated/wireguard-server.json)"
terraform plan
terraform apply
```

**An apply is live at once**, and a wrong rule can cut the desktop off. The way
back in is the home network: `https://192.168.1.201` from any device there
(`wan_admin` in `rules.tf`, and the two rules `config.xml` brings).

Before a change that matters, save the configuration: System > Configuration >
Backups on the firewall.

A rule made by hand on the firewall is not in the state, so no plan shows or
removes it. Compare Firewall > Rules with `rules.tf` now and then.

## On a new firewall

1. The WireGuard key pair, unless a copy of
   `.generated/wireguard-server.json` is at hand:

   ```bash
   (umask 077; mkdir -p .generated; k=$(wg genkey); printf '{"private_key": "%s", "public_key": "%s"}\n' "$k" "$(echo "$k" | wg pubkey)" > .generated/wireguard-server.json)
   ```

2. Two settings pages always exist, so they are taken over, not made:

   ```bash
   terraform init
   terraform import opnsense_wireguard_settings.this wireguard_settings
   terraform import opnsense_dnsmasq_settings.this dnsmasq_settings
   ```

3. `terraform apply`.
