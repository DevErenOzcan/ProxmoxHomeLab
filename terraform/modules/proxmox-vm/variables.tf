variable "vm_id" {
  description = "Proxmox VM ID, from terraform/config/homelab.yml. Never 9000-9999: those are the data disks'."
  type        = number
  validation {
    condition     = var.vm_id < 9000 || var.vm_id > 9999
    error_message = "IDs 9000-9999 belong to the data disks: a VM with one of them would own, and on deletion destroy, those disks."
  }
}

variable "name" {
  type = string
}

variable "node" {
  description = "Proxmox node name."
  type        = string
}

variable "description" {
  type    = string
  default = "Managed by Terraform."
}

variable "tags" {
  type    = list(string)
  default = []
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type = number
}

variable "bios" {
  description = "seabios, or ovmf for UEFI (needed for GPU passthrough)."
  type        = string
  default     = "seabios"
  validation {
    condition     = contains(["seabios", "ovmf"], var.bios)
    error_message = "bios is seabios or ovmf."
  }
}

variable "secure_boot" {
  description = "With ovmf: enroll Microsoft's keys, which turns Secure Boot on."
  type        = bool
  default     = false
}

variable "os_image" {
  description = "The bootc qcow2 the OS disk is imported from, on the host's \"local\" storage: local:import/<file>, or a disk image in local:iso/<file>.img. Used only when the VM is created."
  type        = string
}

variable "os_disk_size_gb" {
  type    = number
  default = 20
}

variable "os_disk_backup" {
  description = "Back the OS disk up? Only for a VM whose OS holds state that is not in git yet (the firewall's config.xml)."
  type        = bool
  default     = false
}

variable "os_datastore" {
  description = "Where the OS disk, EFI disk and cloud-init drive live: the system NVMe's thin pool."
  type        = string
  default     = "local-lvm"
}

variable "data_disks" {
  description = "Data disks to attach, in order (scsi1, scsi2, ...): entries of module.globals.data_disks."
  type = list(object({
    name    = string
    volume  = string
    storage = string
    size_gb = number
    backup  = bool
  }))
  default = []
}

variable "networks" {
  description = "NICs in order (net0, net1, ...). mac_address null lets Proxmox pick one."
  type = list(object({
    bridge      = string
    mac_address = optional(string)
  }))
}

variable "hostpci" {
  description = "PCI devices passed through, keyed hostpciN: { id = \"0000:01:00.0\", xvga = false }. Always one function per entry."
  type = map(object({
    id   = string
    xvga = optional(bool, false)
  }))
  default = {}
  # A device without a function ("0000:06:00") is "All Functions". On this
  # laptop that takes the APU's USB controllers too, vfio then resets the
  # bridge they hang off, and nothing on it works again until the host
  # reboots (docs/decisions/0008).
  validation {
    condition     = alltrue([for d in values(var.hostpci) : can(regex("^[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}[.][0-7]$", d.id))])
    error_message = "Pass PCI devices one function at a time (0000:06:00.0), never a whole device (0000:06:00): docs/decisions/0008."
  }
}

variable "cdrom_file_id" {
  description = "An ISO on the host (local:iso/<file>) in the VM's CD drive (ide2), or null for none. Not booted from: the OS disk stays first."
  type        = string
  default     = null
}

variable "usb_ports" {
  description = "Host USB ports (bus-port, e.g. \"1-2\") passed through."
  type        = list(string)
  default     = []
}

variable "vga" {
  description = "Virtual display: \"none\" with a passed-through GPU, \"serial0\" for a serial console."
  type        = string
  default     = "serial0"
}

variable "cloud_init" {
  description = "Per-VM identity for images that read cloud-init: address (CIDR), gateway, dns, search_domain, user, ssh_keys. null: no cloud-init drive."
  type = object({
    address       = string
    gateway       = string
    dns           = list(string)
    search_domain = string
    user          = string
    ssh_keys      = list(string)
  })
  default = null
}

variable "os_type" {
  description = "Proxmox's guest OS type: l26 for Linux, other for FreeBSD (OPNsense)."
  type        = string
  default     = "l26"
}

variable "guest_agent" {
  description = "Whether the guest runs qemu-guest-agent. Every bootc image here does; with it on and no agent, shutdowns from the host wait for a timeout."
  type        = bool
  default     = true
}

variable "started" {
  type    = bool
  default = true
}

variable "on_boot" {
  type    = bool
  default = true
}

variable "startup_order" {
  description = "Boot order among VMs that start with the host; null for none."
  type        = number
  default     = null
}
