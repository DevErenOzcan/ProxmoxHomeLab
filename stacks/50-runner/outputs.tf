output "vm_id" {
  value = module.runner.vm_id
}

output "ipv4_addresses" {
  description = "As the guest agent reports them."
  value       = module.runner.ipv4_addresses
}
