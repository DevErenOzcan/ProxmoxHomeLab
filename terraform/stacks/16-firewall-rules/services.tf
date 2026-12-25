# --- WireGuard: remote access (docs/decisions/0013) --------------------------

# The instance's key pair, on the controller next to api.env, so that a
# rebuilt firewall gets the same key and no device has to be touched.
locals {
  wg_key = jsondecode(file("${path.module}/../15-firewall/.generated/wireguard-server.json"))
  # The rest wait for their device's key.
  wg_peers = { for p in local.wg.peers : p.name => p if try(p.public_key, "") != "" && try(p.public_key, null) != null }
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
  name           = "homelab"
  port           = local.wg.port
  tunnel_address = ["${local.wg.address}/${split("/", local.wg.cidr)[1]}"]
  private_key    = local.wg_key.private_key
  public_key     = local.wg_key.public_key
  mtu            = 1420
  peers          = [for p in opnsense_wireguard_client.peer : p.id]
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
