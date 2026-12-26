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

  # The state is on the runner phone, where the pipelines run
  # (.forgejo/workflows/terraform): elsewhere this path is not writable, so a
  # plan or apply by hand stops before it does anything.
  backend "local" {
    path = "/var/mnt/terraform-state/16-firewall-rules.tfstate"
  }
}

# The API key of OPNsense's user terraform from the environment:
# OPNSENSE_API_KEY and OPNSENSE_API_SECRET, secrets in Forgejo.
provider "opnsense" {
  uri            = "https://${module.globals.networks.lan.gateway}"
  allow_insecure = true # the firewall's self-signed certificate
}
