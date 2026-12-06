variable "os_image" {
  description = "The OPNsense nano image on the host's \"local\" storage. Only used when the VM is created."
  type        = string
  default     = "local:import/opnsense-26.7-nano.raw"
}

variable "guest_agent" {
  description = "True once the os-qemu-guest-agent plugin is installed in OPNsense."
  type        = bool
  default     = false
}
