# =============================================================================
# 40-mail - CentOS Stream 10 bootc running deverenozcan.com's mail
# =============================================================================
# In the DMZ, the one VM there that the internet reaches: the firewall
# forwards SMTP, submission and IMAP to it (docs/decisions/0014), and lets it
# out on 25 and 443 only. A compromised mail server still reaches neither the
# LAN nor the home network, nor its DMZ neighbours.
#
# Postfix, Dovecot and rspamd come from images/mail; the mailboxes and
# everything else that must survive a rebuilt VM are on its "mail" data disk.

module "globals" {
  source = "../../modules/globals"
}

locals {
  vm  = module.globals.vms.mail
  net = module.globals.networks.dmz
}

module "mail" {
  source = "../../modules/proxmox-vm"

  vm_id       = local.vm.id
  name        = local.vm.name
  node        = module.globals.proxmox.node
  description = "deverenozcan.com's mail: CentOS Stream 10 bootc with Postfix, Dovecot and rspamd. Managed by Terraform (stacks/40-mail)."
  tags        = ["centos", "mail", "bootc", "dmz", "terraform"]

  # rspamd and valkey are the larger part of it; 2 GB leaves room for both.
  cores = 2
  # Postfix, Dovecot, rspamd and valkey fit, with the image's zram behind
  # them; the host's budget has no room for 2 GB (docs/decisions/0017).
  memory_mb = 1536

  os_image        = var.os_image
  os_disk_size_gb = 20

  # The "mail" disk: mailboxes, passwords, DKIM key, certificate.
  data_disks = [
    for key, disk in module.globals.data_disks : disk if disk.vm == "mail"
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

  # After the firewall (1), the desktop (2) and centos-podman (3).
  on_boot       = true
  startup_order = 4
}
