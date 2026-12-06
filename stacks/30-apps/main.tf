# =============================================================================
# 30-apps - the apps VM: CentOS Stream 10 bootc, Podman + Quadlet
# =============================================================================
# In the DMZ: whatever gets published to the outside runs here, and a
# compromised app reaches neither the LAN nor the home network (the
# firewall's DMZ rules), nor its DMZ neighbours (guest isolation on the host).
#
# The VM itself is generic; what it runs comes from images/apps. Its identity
# - address, user, SSH key - comes from cloud-init below.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm  = module.globals.vms.apps
  net = module.globals.networks.dmz
}

module "apps" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = module.globals.proxmox.node
  description = "Apps: CentOS Stream 10 bootc image, Podman Quadlets with auto-update. Managed by Terraform (stacks/30-apps)."
  tags        = ["apps", "bootc", "dmz", "terraform"]

  cores     = 2
  memory_mb = 4 * 1024

  os_image        = var.os_image
  os_disk_size_gb = 20

  # One entry per stateful app, from config/homelab.yml; none yet.
  data_disks = [
    for key, disk in module.globals.data_disks : disk if disk.vm == "apps"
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

  # After the firewall (1) and the desktop (2).
  on_boot       = true
  startup_order = 3
}
