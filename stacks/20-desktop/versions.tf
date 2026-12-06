terraform {
  required_version = ">= 1.5"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # .terraform.lock.hcl pins the exact version.
      version = "~> 0.113"
    }
  }

  # State stays on the controller, in this directory (git-ignored). The
  # controller's home is a backed-up data disk.
  backend "local" {}
}

# root@pam with a password: passing a PCI device through by its raw ID is
# refused to API tokens. Both come from the environment, never from a file:
#   PROXMOX_VE_USERNAME=root@pam  PROXMOX_VE_PASSWORD=...
provider "proxmox" {
  endpoint = module.globals.proxmox.endpoint
  insecure = true # the host's self-signed certificate
}
