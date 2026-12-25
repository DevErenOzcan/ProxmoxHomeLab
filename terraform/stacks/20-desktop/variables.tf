variable "os_image" {
  description = "The bootc qcow2 the OS disk is imported from, on the host's \"local\" storage. Only used when the VM is created; afterwards the VM follows the image with `bootc upgrade`."
  type        = string
  default     = "local:import/bluefin-bootc-desktop.qcow2"
}
