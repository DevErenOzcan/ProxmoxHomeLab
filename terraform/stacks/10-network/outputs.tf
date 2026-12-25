output "bridges" {
  value = { for key, bridge in proxmox_network_linux_bridge.guest : key => bridge.name }
}
