terraform {
  required_version = ">= 1.5"

  required_providers {
    opnsense = {
      source = "browningluke/opnsense"
      # .terraform.lock.hcl pins the exact version. A 0.x provider: read its
      # changelog before raising this.
      version = "~> 0.28.0"
    }
  }

  # State stays on the controller, in this directory (git-ignored). It holds
  # the WireGuard private key.
  backend "local" {}
}

# The API key from the environment, never from a file in git:
#   set -a; . ../15-firewall/.generated/api.env; set +a
provider "opnsense" {
  uri            = "https://${module.globals.networks.lan.gateway}"
  allow_insecure = true # the firewall's self-signed certificate
}
