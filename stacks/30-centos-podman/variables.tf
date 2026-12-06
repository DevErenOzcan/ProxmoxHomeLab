variable "os_image" {
  description = "The bootc qcow2 the OS disk is imported from, on the host's \"local\" storage. Only used when the VM is created; afterwards it follows the image with `bootc upgrade`."
  type        = string
  default     = "local:import/homelab-centos-podman.qcow2"
}

variable "admin_user" {
  description = "The login user cloud-init creates. SSH keys only, no password."
  type        = string
  default     = "admin"
}

variable "ssh_keys" {
  description = "Public keys that may log in as admin_user: the controller's."
  type        = list(string)
  default = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJrgb4sc8ZVmeUkPyP/I4a2aZ7U4khSq4ePA7ivv5+qV controller-ubuntu-desktop",
  ]
}
