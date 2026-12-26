# --- WireGuard: remote access (docs/decisions/0013) --------------------------

locals {
  # No instance and no peers until the firewall's own key pair exists: the
  # public half in homelab.yml, the private one a secret in Forgejo.
  wg_on = local.wg.public_key != ""

  # The rest wait for their device's key.
  wg_peers = { for p in local.wg.peers : p.name => p if local.wg_on && p.public_key != "" }
}

resource "opnsense_wireguard_settings" "this" {
  enabled = true
}

resource "opnsense_wireguard_client" "peer" {
  for_each = local.wg_peers

  name           = each.key
  public_key     = each.value.public_key
  tunnel_address = ["${each.value.address}/32"]
}

resource "opnsense_wireguard_server" "homelab" {
  count = local.wg_on ? 1 : 0

  name           = "homelab"
  port           = local.wg.port
  tunnel_address = ["${local.wg.address}/${split("/", local.wg.cidr)[1]}"]
  private_key    = var.wireguard_private_key
  public_key     = local.wg.public_key
  mtu            = 1420
  peers          = [for p in opnsense_wireguard_client.peer : p.id]
}

# An interface of its own: OPNsense's automatic source NAT then takes the tunnel
# to the internet. Its address comes from the instance. Needs OPNsense 26.7.7,
# and the page Interfaces: Assignments for the API user.
resource "opnsense_interfaces_assignment" "wireguard" {
  count = local.wg_on ? 1 : 0

  device      = opnsense_wireguard_server.homelab[0].device
  description = "VPN"
}

# --- DNS: Unbound answers the segments ---------------------------------------

# They cannot ask the home router directly; the firewall does.
resource "opnsense_unbound_forward" "home_router" {
  domain      = ""
  server_ip   = local.net.home.gateway
  server_port = 53
}

# Names the lab resolves to an inside address instead of the public one, so
# that the desktop reaches the mail server directly, with the certificate's
# name, rather than through the home router (which may not hairpin).
resource "opnsense_unbound_host_override" "mail" {
  hostname    = split(".", local.mail.hostname)[0]
  domain      = join(".", slice(split(".", local.mail.hostname), 1, length(split(".", local.mail.hostname))))
  server      = local.vms.mail.address
  description = "The mail server, from inside"
}

# Only inside: it has no public name.
resource "opnsense_unbound_host_override" "runner" {
  hostname    = split(".", local.runner.hostname)[0]
  domain      = join(".", slice(split(".", local.runner.hostname), 1, length(split(".", local.runner.hostname))))
  server      = local.runner.address
  description = "The runner (the phone): registry mirror and status page"
}

# One name per machine or app: <name>.deverenozcan.com, written here and not in
# Cloudflare, so only the lab can look it up. An app on centos-podman gets a
# line of its own, with that VM's address. The mail server's is above.
locals {
  local_names = {
    forgejo = local.runner.address
    pve     = local.net.mgmt.host_address
    fw      = local.net.lan.gateway
    desktop = local.vms.desktop.address
    podman  = local.vms["centos-podman"].address
  }
}

resource "opnsense_unbound_host_override" "local" {
  for_each = local.local_names

  hostname    = each.key
  domain      = module.globals.domain
  server      = each.value
  description = "Only inside the lab"
}

# Unbound gives the firewall's own name the address of every interface, and a
# machine may reach only one of them: the name fw above is the only answer.
resource "opnsense_unbound_settings" "this" {
  general = {
    enabled                  = true
    local_zone_type          = "transparent"
    register_systems_records = false
  }

  depends_on = [opnsense_unbound_host_override.local]
}

# The page always exists: it is taken over, not made.
import {
  to = opnsense_unbound_settings.this
  id = "unbound_settings"
}

# --- DHCP: Dnsmasq, on the segments with a pool in homelab.yml ---------------

locals {
  dhcp = { for key, n in local.net : key => n if can(n.dhcp.from) }
}

resource "opnsense_dnsmasq_settings" "this" {
  # Off, as the firewall was found on 2026-12-25: every machine in the lab has
  # a fixed address. True hands out the pools below.
  enabled    = false
  interfaces = [for n in local.dhcp : n.if]

  # Unbound owns port 53.
  dns = {
    port = 53053
  }
}

resource "opnsense_dnsmasq_range" "pool" {
  for_each = local.dhcp

  interface     = each.value.if
  start_address = each.value.dhcp.from
  end_address   = each.value.dhcp.to
  description   = "${upper(each.key)} pool"
  lease_time    = 86400
  # Every segment in homelab.yml is a /24.
  subnet_mask = "255.255.255.0"
  # Only for IPv6 router advertisements; OPNsense stores them anyway.
  ra_interval        = 60
  ra_router_lifetime = 1200
}
