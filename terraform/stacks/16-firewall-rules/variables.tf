# From the environment, never from a file in git (docs/terraform/16-firewall-rules.md). A rebuilt firewall
# gets the same key, and no device has to be touched.
variable "wireguard_key" {
  description = "The WireGuard instance's key pair."
  type = object({
    private_key = string
    public_key  = string
  })
  sensitive = true
}
