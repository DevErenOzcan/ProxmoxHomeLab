# =============================================================================
# 16-firewall-rules - what OPNsense does: rules, NAT, WireGuard, DNS, DHCP
# =============================================================================
# The VM and its first configuration (interfaces, gateway, API key) are
# 15-firewall's; this stack talks to the running firewall's API. Every change
# is live at once. docs/network/network-map-2026-12.html is the picture.
#
#   aliases.tf     names for addresses and ports
#   rules.tf       the firewall rules
#   nat.tf         port forwards for mail
#   services.tf    WireGuard, Unbound (DNS), Dnsmasq (DHCP)
#   system.tf      kernel settings
#
# Everything on the firewall belongs here, in the state. Only its users and
# what it needs before Terraform can reach it (addresses, SSH) are in
# ansible/firewall. A rule added by hand is neither shown nor removed by a plan.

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
