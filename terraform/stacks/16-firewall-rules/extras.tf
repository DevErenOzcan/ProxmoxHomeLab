# What the provider has no resource for: the source NAT mode, and the guest
# agent that lets Proxmox shut the firewall down cleanly and freeze it for
# backups (then guest_agent = true in 15-firewall). The script changes only
# what differs; it takes the API key from the environment, as the provider.
resource "terraform_data" "extras" {
  triggers_replace = filesha256("${path.module}/files/extras.py")

  provisioner "local-exec" {
    command = "python3 ${path.module}/files/extras.py https://${local.net.lan.gateway}"
  }
}
