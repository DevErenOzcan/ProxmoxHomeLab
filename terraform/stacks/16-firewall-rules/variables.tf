# TF_VAR_wireguard_private_key, a secret in Forgejo (docs/terraform/16-firewall-rules.md).
variable "wireguard_private_key" {
  description = "The private half of remote_access.wireguard.public_key in homelab.yml."
  type        = string
  sensitive   = true
  default     = ""
}
