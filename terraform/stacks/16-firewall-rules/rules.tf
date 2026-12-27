# Only the pass rules the allowed flows need. Everything else ends at the
# interface's default deny, which OPNsense logs. Replies ride the state of the
# connection they answer. Rules are evaluated by sequence on the interface
# where a packet comes in, first match wins.
#
# config.xml also carries the home network's HTTPS and SSH to the firewall
# from the first boot (sequence 5, ansible/firewall), so the API is reachable
# before this stack has run; wan_admin is the same rule, kept on purpose.
#
# Left out of a rule: protocol any, source and destination any, logged.

locals {
  rules = {
    # ---- WAN -----------------------------------------------------------------
    # The home router forwards this port here from the internet: any source.
    wan_wireguard = {
      description = "WireGuard in"
      interface   = local.net.home.if
      sequence    = 10
      protocol    = "UDP"
      destination = "(self)"
      port        = tostring(local.wg.port)
    }

    # Every home device, and the host: the way in when anything else is down.
    wan_admin = {
      description = "Home network may reach this firewall's web UI and SSH"
      interface   = local.net.home.if
      sequence    = 20
      protocol    = "TCP"
      source      = "HOME_LAN"
      destination = "(self)"
      port        = "FW_ADMIN_PORTS"
    }

    # The one way from home into the lab: Deskflow, a home computer sharing its
    # keyboard and mouse with the desktop (docs/decisions/0013). The home device
    # needs a route to 10.10.0.0/16 via this firewall's WAN address; the
    # desktop's answers ride the state.
    wan_deskflow = {
      description = "Home network may reach Deskflow on the desktop"
      interface   = local.net.home.if
      sequence    = 30
      protocol    = "TCP"
      source      = "HOME_LAN"
      destination = "DESKTOP"
      port        = "24800"
    }

    # Mail from the internet: the home router forwards the mail ports to this
    # address, the port forwards (nat.tf) send them on to the mail
    # server, and this rule lets them through. It matches the translated
    # address: OPNsense rewrites the destination before the rules see it.
    wan_mail = {
      description = "Internet may reach the mail server"
      interface   = local.net.home.if
      sequence    = 40
      protocol    = "TCP"
      destination = "MAIL"
      port        = "MAIL_PORTS"
    }

    # ---- MGMT: no pass rule. The host's own connections into the lab stop at
    # the default deny; its replies to the desktop pass by state.

    # ---- LAN -----------------------------------------------------------------
    # With anti-lockout off (config.xml), only the desktop and the runner reach
    # the GUI.
    lan_admin = {
      description = "Desktop may reach this firewall's web UI and SSH"
      interface   = local.net.lan.if
      sequence    = 10
      protocol    = "TCP"
      source      = "DESKTOP"
      destination = local.net.lan.gateway
      port        = "FW_ADMIN_PORTS"
    }

    # The pipelines apply this stack over the API (docs/decisions/0023). 443
    # only - SSH stays the desktop's.
    lan_runner_firewall = {
      description = "Runner may reach this firewall's API"
      interface   = local.net.lan.if
      sequence    = 12
      protocol    = "TCP"
      source      = "RUNNER"
      destination = local.net.lan.gateway
      port        = "443"
    }

    lan_host = {
      description = "Desktop may reach the Proxmox host"
      interface   = local.net.lan.if
      sequence    = 20
      protocol    = "TCP"
      source      = "DESKTOP"
      destination = "MGMT_HOST"
      port        = "HOST_ADMIN_PORTS"
    }

    # The router's port forwards (mail, WireGuard) are managed by hand in its
    # web UI; out of WAN, with the firewall's address (hybrid outbound NAT).
    lan_router = {
      description = "Desktop may reach the home router's web UI"
      interface   = local.net.lan.if
      sequence    = 22
      protocol    = "TCP"
      source      = "DESKTOP"
      destination = "HOME_ROUTER"
      port        = "ROUTER_ADMIN_PORTS"
    }

    # Gatus: is the web UI up. 8006 only - SSH stays the desktop's.
    lan_runner_host = {
      description = "Runner may check the Proxmox host's web UI"
      interface   = local.net.lan.if
      sequence    = 25
      protocol    = "TCP"
      source      = "RUNNER"
      destination = "MGMT_HOST"
      port        = "8006"
    }

    # Prometheus' pve-exporter: the host's and the VMs' numbers, with a
    # read-only token (PVEAuditor). 8006 only.
    lan_podman_host = {
      description = "centos-podman may read the Proxmox API"
      interface   = local.net.lan.if
      sequence    = 26
      protocol    = "TCP"
      source      = "CENTOS_PODMAN"
      destination = "MGMT_HOST"
      port        = "8006"
    }

    # Prometheus: the laptop's temperatures and battery, from node-exporter
    # (ansible/proxmox-host, metrics).
    lan_podman_metrics = {
      description = "centos-podman may read the Proxmox host's node-exporter"
      interface   = local.net.lan.if
      sequence    = 27
      protocol    = "TCP"
      source      = "CENTOS_PODMAN"
      destination = "MGMT_HOST"
      port        = "9100"
    }

    lan_dmz = {
      description = "Desktop may reach the DMZ"
      interface   = local.net.lan.if
      sequence    = 30
      protocol    = "TCP"
      source      = "DESKTOP"
      destination = "DMZ_NET"
      port        = "DMZ_PORTS"
    }

    # Roundcube on the mail server (docs/decisions/0019): every LAN device, not
    # only the desktop. The home router forwards no 443, so not from outside.
    lan_webmail = {
      description = "LAN may reach the webmail"
      interface   = local.net.lan.if
      sequence    = 32
      protocol    = "TCP"
      source      = local.net.lan.cidr
      destination = "MAIL"
      port        = "443"
    }

    # Gatus: are the mail server's ports open. Not SSH.
    lan_runner_dmz = {
      description = "Runner may check the DMZ's services"
      interface   = local.net.lan.if
      sequence    = 35
      protocol    = "TCP"
      source      = "RUNNER"
      destination = "DMZ_NET"
      port        = "RUNNER_CHECK_PORTS"
    }

    # Not logged: it matches every connection out.
    lan_internet = {
      description        = "LAN may reach the internet"
      interface          = local.net.lan.if
      sequence           = 40
      source             = local.net.lan.cidr
      destination        = "RFC1918"
      destination_invert = true
      log                = false
    }

    # TCP too: answers that do not fit a UDP datagram are retried over TCP.
    lan_dns = {
      description = "LAN may use the gateway for DNS"
      interface   = local.net.lan.if
      sequence    = 50
      protocol    = "TCP/UDP"
      source      = local.net.lan.cidr
      destination = local.net.lan.gateway
      port        = "53"
    }

    # ---- DMZ: DNS, the registry mirror, and the mail server's way out -----------
    # Everything else in the DMZ has no way out (updates included).
    dmz_dns = {
      description = "DMZ may use the gateway for DNS"
      interface   = local.net.dmz.if
      sequence    = 10
      protocol    = "TCP/UDP"
      source      = local.net.dmz.cidr
      destination = local.net.dmz.gateway
      port        = "53"
    }

    # Mail to other servers (25) and HTTPS (443): the certificate, rspamd's
    # maps, bootc upgrade. Only the mail server, only to the internet.
    dmz_mail_out = {
      description        = "Mail server may reach the internet on 25 and 443"
      interface          = local.net.dmz.if
      sequence           = 20
      protocol           = "TCP"
      source             = "MAIL"
      destination        = "RFC1918"
      destination_invert = true
      port               = "MAIL_OUT_PORTS"
    }

    # The clock: TLS and DKIM both need it right.
    dmz_mail_ntp = {
      description        = "Mail server may reach NTP"
      interface          = local.net.dmz.if
      sequence           = 30
      protocol           = "UDP"
      source             = "MAIL"
      destination        = "RFC1918"
      destination_invert = true
      port               = "123"
    }

    # The one way from the DMZ into the LAN: our own images, from the runner
    # VM's read-only mirror of ghcr.io (docs/decisions/0016). One host, one
    # port; nothing else of the LAN.
    dmz_registry = {
      description = "DMZ may pull images from the runner registry"
      interface   = local.net.dmz.if
      sequence    = 40
      protocol    = "TCP"
      source      = local.net.dmz.cidr
      destination = "RUNNER"
      port        = tostring(local.runner.registry_port)
    }

    # ---- VPN (WireGuard group) ------------------------------------------------
    # docs/decisions/0013: the desktop, and the internet through home (full
    # tunnel). Not the host, the firewall, the DMZ or the home network, except
    # DNS on the tunnel's gateway address. Full-tunnel devices may still use a
    # public resolver through rule 20.
    vpn_desktop = {
      description = "VPN may reach the desktop"
      interface   = "wireguard"
      sequence    = 10
      protocol    = "TCP"
      source      = "VPN_NET"
      destination = "DESKTOP"
      port        = "DESKTOP_PORTS"
    }

    # Split-tunnel clients (vpn-panel) send their DNS into the tunnel: Unbound
    # on the tunnel's own address answers, as it does for the LAN and the DMZ.
    vpn_dns = {
      description = "VPN may use the gateway for DNS"
      interface   = "wireguard"
      sequence    = 12
      protocol    = "TCP/UDP"
      source      = "VPN_NET"
      destination = local.wg.address
      port        = "53"
    }

    # A ping target to test the tunnel with.
    vpn_ping = {
      description = "VPN may ping the desktop"
      interface   = "wireguard"
      sequence    = 14
      protocol    = "ICMP"
      source      = "VPN_NET"
      destination = "DESKTOP"
    }

    vpn_internet = {
      description        = "VPN may reach the internet"
      interface          = "wireguard"
      sequence           = 20
      source             = "VPN_NET"
      destination        = "RFC1918"
      destination_invert = true
    }
  }
}

resource "opnsense_firewall_filter" "this" {
  for_each = local.rules

  description = each.value.description
  sequence    = each.value.sequence

  interface = {
    interface = [each.value.interface]
  }

  filter = {
    action    = "pass"
    direction = "in"
    protocol  = try(each.value.protocol, "any")
    log       = try(each.value.log, true)

    source = {
      net = try(each.value.source, "any")
    }

    destination = {
      net    = try(each.value.destination, "any")
      invert = try(each.value.destination_invert, false)
      port   = try(each.value.port, "")
    }
  }

  # The rules name aliases, and the interface group "wireguard", which exists
  # once an instance does.
  depends_on = [opnsense_firewall_alias.this, opnsense_wireguard_server.homelab]
}
