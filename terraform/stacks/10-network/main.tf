# =============================================================================
# 10-network - the bridges behind the firewall: vmbr1 MGMT, vmbr2 LAN, vmbr3 DMZ
# =============================================================================
# No physical port: the only way in or out is through the firewall VM. The
# host has one address here, on MGMT (networks.mgmt.host_address), and none
# on LAN or DMZ. vmbr0, the home network on nic0, is the installer's and
# stays out of Terraform: a mistake there cuts the host off.
#
# What the bridges cannot say about themselves - the host's route to the
# 10.10.x segments through the firewall, the host's IPv6 off on them, guests
# isolated from each other in the DMZ - is the host's Ansible
# (ansible/proxmox-host, guest_isolation and mgmt_route), from the same
# terraform/config/homelab.yml.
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
  # No ports: the firewall VM's NIC is the segment's gateway. An address
  # only where the host is a member (MGMT).
  ports   = []
  address = try("${each.value.host_address}/${split("/", each.value.cidr)[1]}", null)
}
