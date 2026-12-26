# ansible - the machines' own OS

> **Code:** [`ansible/`](../../ansible). Each playbook runs from its own directory on the controller, with the venv active.

Ansible is for what is files on a machine and has no API
([0021](../decisions/0021-terraform-or-ansible.md)): the Proxmox host's own
OS, the phone, and the firewall's very first configuration, which opens the
API Terraform uses from then on.

```mermaid
flowchart LR
  ctl["controller"] -->|SSH| host["proxmox-host<br/>pve1"]
  ctl -->|SSH| phone["telephone<br/>runner phone"]
  ctl -->|"once, serial console"| fw["firewall<br/>VM 100's first boot"]
  fw -.->|"from then on"| tf["Terraform<br/>16-firewall-rules"]
```

| Page | Machine | Runs |
|---|---|---|
| [proxmox-host](proxmox-host.md) | `pve1`: repositories, packages, disk volumes, GPU passthrough, its network, backups export | whenever the host changes; `--check --diff` first |
| [telephone](telephone.md) | the runner phone: Forgejo, `deploy-agent`, `build-agent`, its LAN link | from the controller, never from a pipeline |
| [firewall](firewall.md) | VM 100, OPNsense: `config.xml` on first boot | once, only for a firewall that does not exist |
