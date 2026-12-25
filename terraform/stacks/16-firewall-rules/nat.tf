# OPNsense's automatic source NAT covers the assigned interfaces. The
# WireGuard instance is not assigned, so the tunnel's way to the internet is
# written here. It needs the mode "hybrid" (Firewall, NAT, Outbound), which
# the provider cannot set: extras.tf does.
resource "opnsense_firewall_nat" "vpn_internet" {
  description = "VPN to the internet, as the firewall's WAN address"
  interface   = local.net.home.if
  sequence    = 100
  protocol    = "any"

  source = {
    net = local.wg.cidr
  }

  destination = {
    net    = "RFC1918"
    invert = true
  }

  target = {
    ip = local.vms.firewall.address
  }

  depends_on = [opnsense_firewall_alias.this]
}

# Mail from the internet: what arrives at the WAN address on a mail port goes
# to the mail server, on the same port (docs/decisions/0014). The rule
# wan_mail lets it through.
resource "opnsense_firewall_nat_port_forward" "mail" {
  for_each = toset(local.mail_ports)

  description = "Mail port ${each.key} to the mail server"
  interface   = [local.net.home.if]
  sequence    = 100
  protocol    = "tcp"

  destination = {
    net  = "wanip"
    port = each.key
  }

  target = {
    ip   = local.vms.mail.address
    port = each.key
  }
}
