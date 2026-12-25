output "vm_id" {
  value = proxmox_virtual_environment_vm.this.vm_id
}

output "mac_addresses" {
  description = "One per NIC, in order."
  value       = proxmox_virtual_environment_vm.this.mac_addresses
}

output "ipv4_addresses" {
  description = "As the guest agent reports them."
  value       = proxmox_virtual_environment_vm.this.ipv4_addresses
}
