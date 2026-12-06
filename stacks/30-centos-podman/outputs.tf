output "vm_id" {
  value = module.centos_podman.vm_id
}

output "ipv4_addresses" {
  description = "As the guest agent reports them."
  value       = module.centos_podman.ipv4_addresses
}
