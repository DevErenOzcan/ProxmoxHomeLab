# =============================================================================
# 10-network - the guest bridges vmbr1-vmbr3
# =============================================================================
# The internal segments behind the firewall VM: no physical port, and no host
# address, IPv4 or IPv6 - the only way in or out is through the firewall.
# vmbr0, the home network on nic0, is the installer's and stays out of
# Terraform: a mistake there cuts the host off.
#
# What the bridges cannot say about themselves - the host's IPv6 off on
# them, guests isolated from each other in the DMZ and LAB - is the host's
# Ansible (bootstrap/proxmox-host, guest_isolation), from the same
# config/homelab.yml.
#
# Applied before any VM stack: every VM's NIC names one of these.

module "globals" {
  source = "../../modules/globals"
}

locals {
  guest_networks = {
    for key, net in module.globals.networks : key => net if key != "home"
  }
}

resource "proxmox_network_linux_bridge" "guest" {
  for_each = local.guest_networks

  node_name = module.globals.proxmox.node
  name      = each.value.bridge
  comment   = each.value.comment
  autostart = true
  # No ports, no address: the firewall VM's NIC is the segment's gateway.
  ports = []
}
