# =============================================================================
# 05-storage - where Proxmox keeps things: storages, data disks, the backup job
# =============================================================================
# The volumes and filesystems underneath (volume groups, thin pool, ext4, the
# mount) are the host's bootstrap: ansible/proxmox-host, role pve_storage.
# Applied after it and before any VM stack, whose disks name these.
#
#   local    the installer's directory: images to import, ISOs, snippets
#   backup   an ext4 volume on the system disk, vzdump's target
#   vmdata   the second NVMe as an LVM-thin pool, data disks only
#
# Nothing here deletes data: the storages and the job are definitions, and a
# data disk that leaves homelab.yml stays on the pool until it is removed by
# hand.

module "globals" {
  source = "../../modules/globals"
}

locals {
  node = module.globals.proxmox.node
  # The host's own address, over MGMT.
  host = module.globals.networks.mgmt.host_address
  # Every data disk is on the one data storage, owned by an ID no VM has:
  # deleting a VM leaves its data alone.
  data_storage = module.globals.data_storage
}

resource "proxmox_storage_directory" "local" {
  id      = "local"
  path    = "/var/lib/vz"
  content = ["import", "iso", "snippets", "vztmpl"]
  shared  = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_storage_directory" "backup" {
  id      = "backup"
  path    = "/var/lib/pve-backup"
  content = ["backup"]
  shared  = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "proxmox_storage_lvmthin" "data" {
  id           = local.data_storage.id
  volume_group = local.data_storage.id
  thin_pool    = "data"
  content      = ["images"]

  lifecycle {
    prevent_destroy = true
  }
}

# With is_mountpoint Proxmox refuses to write backups onto the root filesystem
# when the volume is not mounted. The provider has no argument for it.
resource "terraform_data" "backup_is_mountpoint" {
  triggers_replace = proxmox_storage_directory.backup.id

  provisioner "local-exec" {
    command = "ssh -o BatchMode=yes root@${local.host} pvesm set ${proxmox_storage_directory.backup.id} --is_mountpoint yes"
  }
}

# The provider has no resource for a volume without a VM, so the host makes
# them. Create only: an existing one is left as it is, and growing one is a
# step by hand (ansible/proxmox-host/README.md).
resource "terraform_data" "data_disk" {
  for_each = module.globals.data_disks

  input = {
    volid   = "${each.value.storage}:${each.value.volume}"
    size_gb = each.value.size_gb
  }

  provisioner "local-exec" {
    command = <<-EOT
      ssh -o BatchMode=yes root@${local.host} '
        pvesm list ${each.value.storage} --vmid ${local.data_storage.owner_id} > /tmp/data-disks.$$ || exit 1
        if ! grep -q "^${each.value.storage}:${each.value.volume} " /tmp/data-disks.$$; then
          pvesm alloc ${each.value.storage} ${local.data_storage.owner_id} ${each.value.volume} ${each.value.size_gb}G
        fi
        code=$?; rm -f /tmp/data-disks.$$; exit $code'
    EOT
  }

  lifecycle {
    precondition {
      condition     = can(regex("^[a-z0-9-]{1,20}$", each.value.name)) && contains(keys(module.globals.vms), each.value.vm)
      error_message = "The name becomes the disk's serial: 1-20 of a-z, 0-9 and \"-\"; vm must be a key under vms."
    }
  }

  depends_on = [proxmox_storage_lvmthin.data]
}

# Every VM, but only the disks whose backup flag is on: off for OS disks
# (rebuilt from their images; the firewall's is the exception), and from
# homelab.yml for each data disk.
resource "proxmox_backup_job" "data" {
  id       = "homelab-data"
  schedule = "03:00"
  storage  = proxmox_storage_directory.backup.id
  all      = true
  enabled  = true
  # The VM keeps running; the guest agent freezes its filesystems for the
  # moment the backup starts.
  mode     = "snapshot"
  compress = "zstd"
  prune_backups = {
    keep-daily  = "7"
    keep-weekly = "4"
  }
}
