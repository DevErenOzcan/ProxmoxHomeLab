# =============================================================================
# 30-centos-podman - CentOS Stream 10 bootc running Podman + Quadlet,
# where the apps run
# =============================================================================
# In the LAN (docs/decisions/0017): the apps used from home and over the VPN.
# Nothing that faces the internet runs here; that gets a VM of its own in the
# DMZ, as the mail server has.
#
# The VM itself is generic; what it runs comes from bootc/centos-podman. Its identity
# - address, user, SSH key - comes from cloud-init below.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm  = module.globals.vms["centos-podman"]
  net = module.globals.networks.lan
}

module "centos_podman" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = module.globals.proxmox.node
  description = "CentOS Stream 10 bootc image running the apps as Podman Quadlets with auto-update. Managed by Terraform (stacks/30-centos-podman)."
  tags        = ["centos", "podman", "bootc", "lan", "terraform"]

  cores = 2
  # Caddy, the apps, Prometheus and Grafana. 0017 had halved it to make room
  # for mail; since the runner moved to the phone the host has room again.
  memory_mb = 6 * 1024

  os_image        = var.os_image
  os_disk_size_gb = 20

  # One entry per stateful app, from terraform/config/homelab.yml; none yet.
  data_disks = [
    for key, disk in module.globals.data_disks : disk if disk.vm == "centos-podman"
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
