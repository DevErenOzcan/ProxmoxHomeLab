output "vm_id" {
  value = module.apps.vm_id
}

output "ipv4_addresses" {
  description = "As the guest agent reports them."
  value       = module.apps.ipv4_addresses
}
