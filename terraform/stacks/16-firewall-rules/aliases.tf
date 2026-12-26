# Names for addresses and ports; the rules use them. A rule takes one port or
# one port alias.

locals {
  aliases = {
    HOME_LAN = {
      type        = "network"
      content     = [local.net.home.cidr]
      description = "The house network the Proxmox host also lives on"
    }
    RFC1918 = {
      type        = "network"
      content     = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
      description = "Every private range; ! RFC1918 is the internet"
    }
    DESKTOP = {
      type        = "host"
      content     = [local.vms.desktop.address]
      description = "VM 102, the desktop: the only way into the lab"
    }
    MGMT_HOST = {
      type        = "host"
      content     = [local.net.mgmt.host_address]
      description = "The Proxmox host on MGMT"
    }
    DMZ_NET = {
      type        = "network"
      content     = [local.net.dmz.cidr]
      description = "The DMZ segment"
    }
    VPN_NET = {
      type        = "network"
      content     = [local.wg.cidr]
      description = "WireGuard road-warrior tunnel (remote access)"
    }
    FW_ADMIN_PORTS = {
      type        = "port"
      content     = ["443", "22"]
      description = "This firewall's web UI and SSH"
    }
    HOST_ADMIN_PORTS = {
      type        = "port"
      content     = ["22", "8006"]
      description = "The Proxmox host's SSH and web UI"
    }
    DMZ_PORTS = {
      type        = "port"
      content     = ["22", "80", "443", "465", "587", "993"]
      description = "What the desktop may open in the DMZ (SSH, web, mail clients)"
    }
    MAIL = {
      type        = "host"
      content     = [local.vms.mail.address]
      description = "VM 120, the mail server (docs/decisions/0014)"
    }
    MAIL_PORTS = {
      type        = "port"
      content     = local.mail_ports
      description = "SMTP, submission and IMAP, forwarded to the mail server"
    }
    MAIL_OUT_PORTS = {
      type        = "port"
      content     = ["25", "587", "443"]
      description = "Where the mail server may go: other mail servers, the relay (Brevo, 587), HTTPS (Let's Encrypt, Cloudflare's API, ghcr.io, rspamd's maps)"
    }
    RUNNER = {
      type        = "host"
      content     = [local.runner.address]
      description = "The runner, an old phone in the LAN: registry mirror and status checks (docs/decisions/0017)"
    }
    PODMAN = {
      type        = "host"
      content     = [local.vms["centos-podman"].address]
      description = "VM 110, the apps and Traefik in front of the lab's web pages (docs/decisions/0024)"
    }
    RUNNER_CHECK_PORTS = {
      type        = "port"
      content     = local.mail_ports
      description = "What the runner's status checks open in the DMZ: the mail server's ports"
    }
    DESKTOP_PORTS = {
      type        = "port"
      content     = ["22", "3389"]
      description = "SSH and RDP on the desktop"
    }
    HOME_ROUTER = {
      type        = "host"
      content     = [local.net.home.gateway]
      description = "The home router (ONT): port forwards for mail and WireGuard"
    }
    ROUTER_ADMIN_PORTS = {
      type        = "port"
      content     = ["80", "443"]
      description = "The home router's web UI"
    }
  }
}

resource "opnsense_firewall_alias" "this" {
  for_each = local.aliases

  name        = each.key
  type        = each.value.type
  content     = each.value.content
  description = each.value.description
}
