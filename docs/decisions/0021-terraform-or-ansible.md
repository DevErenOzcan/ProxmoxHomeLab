# 0021 - Terraform for what has an API, Ansible for the rest

**Status:** Accepted, 2026-12-25.

## Context

Ansible wrote the Proxmox host, its storages and backup job, the firewall's
rules and the runner phone; Terraform the VMs, the bridges and public DNS.
Part of what Ansible did, Terraform can do better: it shows a change before
making it, and removes what leaves the code.

## Decision

- **What has an API is Terraform's** (`terraform/`). New there: the storages,
  data disks and nightly backup job (`05-storage`), and everything on OPNsense
  after its first boot (`16-firewall-rules`, provider `browningluke/opnsense`).
- **What is files on a machine is Ansible's** (`ansible/`): the Proxmox host's
  own OS (`proxmox-host`), the phone (`telephone`) and, since 2026-12-26, the
  firewall's first configuration (`firewall`), before it has an API.
- The VMs need neither inside: their OS is a bootc image (`bootc/`).

The phone was tried as a Terraform stack the same day: rendered files and a
script over SSH. A plan could not say what would change, nor see what was
changed by hand; `ansible-playbook --check --diff` does both.

## Consequences

- What existed was imported, and the first plans changed nothing.
- Two OPNsense settings, new data disks and `backup`'s mountpoint flag are
  scripts inside Terraform: the provider has no resource for them, so a plan
  does not notice when they are changed by hand.
- The states hold secrets (the WireGuard private key) and are never in git:
  on the controller, and since 2026-12-26 on the phone for the stacks its
  pipelines apply.
