output "vm_id" {
  value = module.desktop.vm_id
}

output "ipv4_addresses" {
  description = "As the guest agent reports them."
  value       = module.desktop.ipv4_addresses
}
