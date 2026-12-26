# Only port forwards: OPNsense's automatic source NAT covers every assigned
# interface, the WireGuard one too (services.tf).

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
