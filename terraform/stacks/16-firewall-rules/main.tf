# =============================================================================
# 16-firewall-rules - what OPNsense does: rules, NAT, WireGuard, DNS, DHCP
# =============================================================================
# The VM and its first configuration (interfaces, gateway, API key) are
# 15-firewall's; this stack talks to the running firewall's API. Every change
# is live at once. docs/network/network-map-2026-12.html is the picture.
#
#   aliases.tf     names for addresses and ports
#   rules.tf       the firewall rules
#   nat.tf         source NAT for the VPN, port forwards for mail
#   services.tf    WireGuard, Unbound (DNS), Dnsmasq (DHCP)
#
# Only what is written here is managed. A rule added by hand on the firewall
# is neither shown nor removed by a plan.

module "globals" {
  source = "../../modules/globals"
}

locals {
  net    = module.globals.networks
  vms    = module.globals.vms
  mail   = module.globals.mail
  runner = module.globals.runner
  wg     = module.globals.wireguard

  mail_ports = [for p in local.mail.ports : tostring(p)]
}
