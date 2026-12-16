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

  # State stays on the controller, in this directory (git-ignored), like
  # every other stack.
  backend "local" {}
}

# An API token from the environment, never from a file:
#   read -rs CLOUDFLARE_API_TOKEN && export CLOUDFLARE_API_TOKEN
# Permissions: Zone / DNS / Edit and Zone / Zone / Read, for deverenozcan.com
# only (README.md).
provider "cloudflare" {}
