output "vm_id" {
  value = module.firewall.vm_id
}

output "image" {
  description = "The nano image the VM was (or would be) created from."
  value       = proxmox_download_file.nano.id
}
