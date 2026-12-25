output "vm_id" {
  value = module.mail.vm_id
}

output "ipv4_addresses" {
  description = "As the guest agent reports them."
  value       = module.mail.ipv4_addresses
}
