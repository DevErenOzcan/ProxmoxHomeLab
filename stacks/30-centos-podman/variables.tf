variable "os_image" {
  description = "The bootc qcow2 the OS disk is imported from, on the host's \"local\" storage. Only used when the VM is created; afterwards it follows the image with `bootc upgrade`."
  type        = string
  default     = "local:import/centos-bootc-podman-server.qcow2"
}

variable "admin_user" {
  description = "The login user cloud-init creates. SSH keys only, no password."
  type        = string
  default     = "admin"
}

variable "ssh_keys" {
  description = "Public keys that may log in as admin_user: the controllers' - the desktop (VM 102, made on 2026-12-07 after the rebuild) and WSL on the laptop."
  type        = list(string)
  default = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE3tkdP2XhAU3CUX1Iy4urEpnm4tgCJrJwLYapdhHtVA controller-desktop",
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMCdb2x7BVEHm0qXNTy2RiEHRV+osCiw7DS5eBQD+yXE ansible-wsl",
  ]
}
