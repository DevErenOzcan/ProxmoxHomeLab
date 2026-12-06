# =============================================================================
# 15-firewall - VM 100, the OPNsense firewall
# =============================================================================
# Router-on-a-stick on the laptop's one NIC: its WAN leg is on the home
# network next to the host, and one leg on each guest bridge is that
# segment's gateway. Every packet between the home network and the lab
# crosses it.
#
#   net0  vmbr0  WAN   192.168.1.201
#   net1  vmbr1  LAN   10.10.10.1
#   net2  vmbr2  DMZ   10.10.20.1
#   net3  vmbr3  LAB   10.10.30.1
#
# OPNsense numbers its interfaces (vtnet0-3) by slot, so the order above is
# what its configuration depends on. The MACs are pinned to the ones its
# configuration was made with; the host's guest isolation names this VM's
# ports (tap100iN) as the segments' only allowed peer.
#
# Only the VM is here. OPNsense's own configuration (interfaces, rules, DHCP,
# DNS) is restored from its config.xml backup, until the network decisions
# (docs/decisions) bring it into code.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm  = module.globals.vms.firewall
  net = module.globals.networks
}

module "firewall" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = module.globals.proxmox.node
  description = "OPNsense firewall: WAN on the home network, gateway of LAN, DMZ and LAB. Managed by Terraform (stacks/15-firewall)."
  tags        = ["firewall", "opnsense", "terraform"]

  cores     = 2
  memory_mb = 2048

  # The OPNsense nano image (serial console, no installer), copied to the
  # host's local:import/ - README.md.
  os_image        = var.os_image
  os_disk_size_gb = 16
  os_type         = "other"
  # Its configuration lives on this disk and nowhere in git yet, so unlike
  # every other OS disk this one is backed up.
  os_disk_backup = true
  # Not in the nano image; the os-qemu-guest-agent plugin adds it. Until it is
  # installed, the host shuts the firewall down over ACPI instead.
  guest_agent = var.guest_agent

  networks = [
    { bridge = local.net.home.bridge, mac_address = "BC:24:11:25:C8:BD" },
    { bridge = local.net.lan.bridge, mac_address = "BC:24:11:05:38:60" },
    { bridge = local.net.dmz.bridge, mac_address = "BC:24:11:80:96:36" },
    { bridge = local.net.lab.bridge, mac_address = "BC:24:11:7E:9B:12" },
  ]

  vga = "serial0"

  # First up, so every segment has its gateway before its guests boot.
  on_boot       = true
  startup_order = 1
}
