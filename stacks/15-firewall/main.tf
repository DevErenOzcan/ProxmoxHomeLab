# =============================================================================
# 15-firewall - VM 100, the OPNsense firewall
# =============================================================================
# Router-on-a-stick on the laptop's one NIC: its WAN leg is on the home
# network next to the host, and one leg on each guest bridge is that
# segment's gateway. Every packet between the home network and the lab
# crosses it.
#
#   net0  vmbr0  WAN   192.168.1.201   wan
#   net1  vmbr1  MGMT  10.10.1.1       opt3
#   net2  vmbr2  LAN   10.10.10.1      lan
#   net3  vmbr3  DMZ   10.10.20.1      opt1
#
# OPNsense numbers its interfaces (vtnet0-3) by slot, so the order above is
# what its configuration depends on. The MACs are pinned; the host's guest
# isolation names this VM's ports (tap100iN) as the segments' only allowed
# peer.
#
# Built from nothing with no step at the console (docs/decisions/0009):
#   1. Terraform downloads the official nano image and checks its SHA-256.
#   2. tools/opnsense/render-config.py writes config.xml from
#      config/homelab.yml (interfaces, addresses, gateway, SSH key, API key)
#      onto a small ISO; with first_boot = true Terraform uploads it and
#      creates the VM stopped, with the ISO in its CD drive.
#   3. tools/opnsense/import-config.py, on the host, starts the VM and answers
#      OPNsense's first-boot configuration importer over the serial console.
#   4. opnsense/site.yml writes aliases, rules, DNS, DHCP and the guest agent
#      through the API.
# README.md has the commands.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm   = module.globals.vms.firewall
  net  = module.globals.networks
  node = module.globals.proxmox.node

  image_name = "OPNsense-${var.opnsense_version}-nano-amd64.img.bz2"
  # What tools/opnsense/render-config.py writes.
  config_iso = "${path.module}/.generated/fw-config.iso"
}

# The nano image: a ready-installed disk (serial console, no installer),
# decompressed by the host. Its checksum is the one on the official list; a
# mismatch fails the download. It lands in local:iso/ as .img, not in
# local:import/: Proxmox (9.3) decompresses a download only for ISO content
# ("decompression not supported for import"). The module imports an iso
# volume through the provider's file_id instead of import-from, which
# refuses one.
resource "proxmox_download_file" "nano" {
  node_name    = local.node
  datastore_id = "local"
  content_type = "iso"

  url                     = "${var.opnsense_mirror}/${var.opnsense_version}/${local.image_name}"
  checksum                = var.opnsense_image_sha256
  checksum_algorithm      = "sha256"
  decompression_algorithm = "bz2"
  file_name               = "opnsense-${var.opnsense_version}-nano.img"

  # The image only matters when the VM is created; a new version is not a
  # reason to download again (or to replace the VM).
  overwrite = false
}

# config.xml on a CD, for the importer. Only while building from nothing: it
# holds the password and API secret hashes and the SSH key.
resource "proxmox_virtual_environment_file" "config_iso" {
  count = var.first_boot ? 1 : 0

  node_name    = local.node
  datastore_id = "local"
  content_type = "iso"

  source_file {
    path      = local.config_iso
    file_name = "fw-config.iso"
  }
}

module "firewall" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = local.node
  description = "OPNsense ${var.opnsense_version} firewall: WAN on the home network, gateway of MGMT, LAN and DMZ. Managed by Terraform (stacks/15-firewall)."
  tags        = ["firewall", "opnsense", "terraform"]

  cores     = 2
  memory_mb = 2048

  os_image        = proxmox_download_file.nano.id
  os_disk_size_gb = 16
  os_type         = "other"
  # The configuration is code now, but the live config.xml still has what the
  # code does not cover (DHCP leases, the GUI's own state); until the rebuild
  # has been tried end to end, the disk stays in the backups.
  os_disk_backup = true
  # Not in the nano image; opnsense/site.yml installs the plugin. Until then
  # the host shuts the firewall down over ACPI instead.
  guest_agent = var.guest_agent

  networks = [
    { bridge = local.net.home.bridge, mac_address = "BC:24:11:25:C8:BD" },
    { bridge = local.net.mgmt.bridge, mac_address = "BC:24:11:05:38:60" },
    { bridge = local.net.lan.bridge, mac_address = "BC:24:11:80:96:36" },
    { bridge = local.net.dmz.bridge, mac_address = "BC:24:11:7E:9B:12" },
  ]

  vga = "serial0"

  cdrom_file_id = var.first_boot ? proxmox_virtual_environment_file.config_iso[0].id : null

  # Created stopped on a first boot: the importer has to be listening on the
  # serial console when OPNsense asks, so import-config.py starts it.
  started = !var.first_boot

  # First up, so every segment has its gateway before its guests boot.
  on_boot       = true
  startup_order = 1
}
