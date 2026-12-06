terraform {
  required_version = ">= 1.5"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # Each stack's .terraform.lock.hcl pins the exact version.
      version = "~> 0.113"
    }
  }
}
