terraform {
  required_version = ">= 1.5"

  required_providers {
    cloudflare = {
      source = "cloudflare/cloudflare"
      # .terraform.lock.hcl pins the exact version (written by the first
      # terraform init on the controller; commit it).
      version = "~> 5.0"
    }
  }

  # The state is on the runner phone, where the pipelines run
  # (.forgejo/workflows/terraform): elsewhere this path is not writable, so a
  # plan or apply by hand stops before it does anything.
  backend "local" {
    path = "/var/mnt/terraform-state/90-dns.tfstate"
  }
}

# An API token from the environment, never from a file:
#   read -rs CLOUDFLARE_API_TOKEN && export CLOUDFLARE_API_TOKEN
# Permissions: Zone / DNS / Edit and Zone / Zone / Read, for deverenozcan.com
# only (docs/terraform/90-dns.md).
provider "cloudflare" {}
