terraform {
  required_version = ">= 1.5"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # .terraform.lock.hcl pins the exact version.
      version = "~> 0.113"
    }
  }

  # The state is on the runner phone, where the pipelines run
  # (.forgejo/workflows/terraform): elsewhere this path is not writable, so a
  # plan or apply by hand stops before it does anything.
  backend "local" {
    path = "/var/mnt/terraform-state/30-centos-podman.tfstate"
  }
}

# root@pam with a password: passing a PCI device through by its raw ID is
# refused to API tokens. Both come from the environment, never from a file:
#   PROXMOX_VE_USERNAME=root@pam  PROXMOX_VE_PASSWORD=...
provider "proxmox" {
  endpoint = module.globals.proxmox.endpoint
  insecure = true # the host's self-signed certificate
}
