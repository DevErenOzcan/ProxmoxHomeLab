variable "opnsense_version" {
  description = "The OPNsense release the VM is built from. Only used when the VM is created; a running firewall updates itself."
  type        = string
  default     = "26.7"
}

variable "opnsense_image_sha256" {
  description = "SHA-256 of OPNsense-<version>-nano-amd64.img.bz2, from the release's official checksum list. Change it together with opnsense_version."
  type        = string
  default     = "28d5e2f37e40d87468a924e3006ef10e2ddc6de485b85333d9e3958c84d0cb9d"
}

variable "opnsense_mirror" {
  description = "Where the release images are downloaded from."
  type        = string
  default     = "https://pkg.opnsense.org/releases"
}

variable "first_boot" {
  description = "True only while building the firewall from nothing: the VM is created stopped, with the generated config.xml on a CD for OPNsense's importer (README.md). Set back to false once the import is done."
  type        = bool
  default     = false
}

variable "guest_agent" {
  description = "The Proxmox side of the guest agent. On by default, so a plain apply never turns it off (which restarts the firewall); only the first build sets it false until opnsense/site.yml has installed the plugin (README.md)."
  type        = bool
  default     = true
}
