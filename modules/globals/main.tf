# =============================================================================
# globals - the homelab's shared facts, as Terraform values
# =============================================================================
# Reads config/homelab.yml, the same file the host's Ansible reads, so a
# bridge, an address or a data disk is written down once. No resources: a
# stack calls this module and uses its outputs.

locals {
  config = yamldecode(file("${path.module}/../../config/homelab.yml"))

  # Each data disk with its volume name on the data storage, keyed
  # "<vm>/<name>": vm-9000-desktop-home, ...
  data_disks = {
    for d in local.config.data_disks.disks :
    "${d.vm}/${d.name}" => merge(d, {
      volume  = "vm-${local.config.data_disks.owner_id}-${d.vm}-${d.name}"
      storage = local.config.data_disks.storage
    })
  }
}

output "domain" {
  description = "The public domain everything is named under."
  value       = local.config.domain
}

output "proxmox" {
  description = "node, address, endpoint of the Proxmox host."
  value       = local.config.proxmox
}

output "networks" {
  description = "home, mgmt, lan, dmz: bridge, cidr, gateway, firewall_nic, if, ..."
  value       = local.config.networks
}

output "vms" {
  description = "Per VM: id, name, address."
  value       = local.config.vms
}

output "data_disks" {
  description = "Per data disk, keyed \"<vm>/<name>\": vm, name, size_gb, backup, volume, storage."
  value       = local.data_disks
}

output "mail" {
  description = "The mail server's public facts: hostname, public_address, dkim_public_key, dmarc, ports."
  value       = local.config.mail
}
