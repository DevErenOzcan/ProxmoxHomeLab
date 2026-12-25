# =============================================================================
# proxmox-vm - one VM the way every VM here is built
# =============================================================================
#   scsi0          the OS disk, imported from a bootc qcow2 on "local";
#                  disposable, not backed up - the image is in git
#   scsi1, scsi2.. the VM's data disks from terraform/config/homelab.yml, attached by
#                  path. They belong to no VM (vm-9000-...), so destroying
#                  or replacing this one leaves them; the serial is the
#                  disk's name, which is how the guest mounts it.
#
# Every disk: virtio-scsi-single with an I/O thread per disk, raw, no host
# cache, discard (freed blocks go back to the thin pool), presented as SSD.
# The guest agent is on: clean shutdowns, addresses in the GUI, and frozen
# filesystems while a backup starts.

locals {
  data_disks      = { for i, d in var.data_disks : "scsi${i + 1}" => d }
  os_image_is_iso = can(regex(":iso/", var.os_image))
}

resource "proxmox_virtual_environment_vm" "this" {
  vm_id       = var.vm_id
  name        = var.name
  node_name   = var.node
  description = var.description
  tags        = sort(var.tags)

  machine = "q35"
  bios    = var.bios

  started = var.started
  on_boot = var.on_boot

  dynamic "startup" {
    for_each = var.startup_order == null ? [] : [var.startup_order]
    content {
      order = startup.value
    }
  }

  cpu {
    cores   = var.cores
    sockets = 1
    type    = "host"
  }

  # No balloon: passthrough pins all guest memory anyway, and a fixed size is
  # what the host's RAM budget is planned with.
  memory {
    dedicated = var.memory_mb
  }

  agent {
    enabled = var.guest_agent
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    interface    = "scsi0"
    datastore_id = var.os_datastore
    # local:import/ goes through import-from; an image that had to land in
    # local:iso/ (a compressed download, see terraform/stacks/15-firewall) is refused
    # there and goes through the provider's file_id.
    import_from = local.os_image_is_iso ? null : var.os_image
    file_id     = local.os_image_is_iso ? var.os_image : null
    size        = var.os_disk_size_gb
    iothread    = true
    discard     = "on"
    ssd         = true
    cache       = "none"
    aio         = "io_uring"
    backup      = var.os_disk_backup
  }

  dynamic "disk" {
    for_each = local.data_disks
    content {
      interface         = disk.key
      datastore_id      = disk.value.storage
      path_in_datastore = disk.value.volume
      file_format       = "raw"
      size              = disk.value.size_gb
      serial            = disk.value.name
      iothread          = true
      discard           = "on"
      ssd               = true
      cache             = "none"
      aio               = "io_uring"
      backup            = disk.value.backup
    }
  }

  dynamic "efi_disk" {
    for_each = var.bios == "ovmf" ? [1] : []
    content {
      datastore_id = var.os_datastore
      type         = "4m"
      # Microsoft's keys enrolled = Secure Boot on.
      pre_enrolled_keys = var.secure_boot
    }
  }

  boot_order = ["scsi0"]

  # Only for a one-off: the firewall's config.xml on its first boot.
  dynamic "cdrom" {
    for_each = var.cdrom_file_id == null ? [] : [var.cdrom_file_id]
    content {
      interface = "ide2"
      file_id   = cdrom.value
    }
  }

  dynamic "network_device" {
    for_each = var.networks
    content {
      bridge      = network_device.value.bridge
      model       = "virtio"
      mac_address = network_device.value.mac_address
      # Filtering is the firewall VM's job; the Proxmox firewall on a NIC would
      # only add the fwbr/fwpr/fwln detour on the host.
      firewall = false
    }
  }

  dynamic "hostpci" {
    for_each = var.hostpci
    content {
      device = hostpci.key
      id     = hostpci.value.id
      xvga   = hostpci.value.xvga
      # An absent rombar reads back as true; saying so keeps plans clean.
      rombar = true
    }
  }

  # USB host ports, not devices: whatever is plugged in there is the guest's.
  dynamic "usb" {
    for_each = var.usb_ports
    content {
      host = usb.value
    }
  }

  # No virtual display when a GPU is passed through; a serial console
  # otherwise (qm terminal <id>), which bootc images log in on.
  vga {
    type = var.vga
  }

  dynamic "serial_device" {
    for_each = var.vga == "serial0" ? [1] : []
    content {
      device = "socket"
    }
  }

  dynamic "initialization" {
    for_each = var.cloud_init == null ? [] : [var.cloud_init]
    content {
      datastore_id = var.os_datastore
      ip_config {
        ipv4 {
          address = initialization.value.address
          gateway = initialization.value.gateway
        }
      }
      dns {
        servers = initialization.value.dns
        domain  = initialization.value.search_domain
      }
      user_account {
        username = initialization.value.user
        keys     = initialization.value.ssh_keys
      }
    }
  }

  operating_system {
    type = var.os_type
  }

  lifecycle {
    ignore_changes = [
      # The provider reads back only usb0-usb3; the desktop has eight ports.
      # They are set at creation and changed with `qm set` afterwards.
      usb,
      # The image only matters at creation, and the API does not report it.
      # A new image reaches a running VM through `bootc upgrade`, never here.
      disk[0].import_from,
      disk[0].file_id,
    ]
  }
}
