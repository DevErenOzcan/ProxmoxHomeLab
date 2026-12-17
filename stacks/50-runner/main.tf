# =============================================================================
# 50-runner - CentOS Stream 10 bootc running the lab's own services
# =============================================================================
# In the LAN, next to the desktop (docs/decisions/0016): a read-only mirror of
# ghcr.io/deverenozcan that the DMZ pulls from, since it has no way out, and
# Gatus status checks. The DMZ reaches it on the registry port only.
#
# Zot, Gatus and Caddy come from images/runner; the CA, Gatus's history and the
# mirrored images are on its "runnerdata" and "registry" data disks.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm  = module.globals.vms.runner
  net = module.globals.networks.lan
}

module "runner" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = module.globals.proxmox.node
  description = "The lab's services: CentOS Stream 10 bootc with a Zot mirror of ghcr.io/deverenozcan and Gatus. Managed by Terraform (stacks/50-runner)."
  tags        = ["centos", "runner", "bootc", "lan", "terraform"]

  # Zot, Gatus and Caddy together stay well under 1 GB; the rest is page
  # cache for the blobs the DMZ pulls.
  cores     = 2
  memory_mb = 2 * 1024

  os_image        = var.os_image
  os_disk_size_gb = 20

  # "runnerdata" (the CA, Gatus) and "registry" (the mirrored images).
  data_disks = [
    for key, disk in module.globals.data_disks : disk if disk.vm == "runner"
  ]

  networks = [
    { bridge = local.net.bridge },
  ]

  cloud_init = {
    address       = "${local.vm.address}/${split("/", local.net.cidr)[1]}"
    gateway       = local.net.gateway
    dns           = [local.net.gateway]
    search_domain = module.globals.domain
    user          = var.admin_user
    ssh_keys      = var.ssh_keys
  }

  # With the desktop (2): before the DMZ VMs (3, 4), which pull from it.
  on_boot       = true
  startup_order = 2
}
