<div align="center">

# ProxmoxHomeLab

**The self-hosted infrastructure behind deverenozcan.com, all of it as code.**<br/>
One Proxmox laptop, a few VMs on it, an old phone next to it, and this
repository: enough to rebuild every one of them from nothing.

![Proxmox VE 9](https://img.shields.io/badge/Proxmox_VE-9-E57000?logo=proxmox&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-stacks-844FBA?logo=terraform&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-host_%26_phone-EE0000?logo=ansible&logoColor=white)
![bootc](https://img.shields.io/badge/bootc-OS_images-294172?logo=podman&logoColor=white)
![OPNsense](https://img.shields.io/badge/OPNsense-firewall-D94F00?logo=opnsense&logoColor=white)
![Forgejo](https://img.shields.io/badge/Forgejo-CI%2FCD-FB923C?logo=forgejo&logoColor=white)

[Architecture](docs/architecture.md) ·
[Rebuild](docs/rebuild.md) ·
[Pipelines](docs/pipelines.md) ·
[Controller](docs/controller.md) ·
[Decisions](docs/decisions/README.md) ·
[All docs](docs/README.md)

</div>

---

## The lab at a glance

```mermaid
flowchart TB
  internet((Internet)) --- router["Home router"]
  router --- fw

  subgraph pve1 ["pve1 · Proxmox VE 9 · Ryzen 7 5800H laptop"]
    fw{{"VM 100 · OPNsense<br/>firewall"}}
    subgraph lan ["LAN · 10.10.10.0/24"]
      desk["VM 102 · desktop<br/>Bluefin · the controller"]
      pod["VM 110 · centos-podman<br/>the apps"]
    end
    subgraph dmz ["DMZ · 10.10.20.0/24"]
      mail["VM 120 · mail<br/>Postfix · Dovecot · rspamd"]
    end
    fw --- lan
    fw --- dmz
  end

  phone["📱 runner phone<br/>Forgejo + runners"]
  phone ---|USB, a port of the LAN| lan
```

| | Machine | What it is | Docs |
|:-:|---|---|---|
| 🖥️ | `pve1` | Proxmox VE 9 on a laptop, 32 GB RAM, two NVMe | [host](docs/ansible/proxmox-host.md) |
| 🛡️ | VM 100 `firewall` | OPNsense, every packet into the lab crosses it | [VM](docs/terraform/15-firewall.md) · [rules](docs/terraform/16-firewall-rules.md) |
| 💻 | VM 102 `desktop` | the workstation and controller, GPU passed through | [VM](docs/terraform/20-desktop.md) · [image](docs/bootc/desktop.md) |
| 📦 | VM 110 `centos-podman` | the apps, Podman Quadlet with auto-update | [VM](docs/terraform/30-centos-podman.md) · [image](docs/bootc/centos-podman.md) |
| ✉️ | VM 120 `mail` | deverenozcan.com's mail | [VM](docs/terraform/40-mail.md) · [image](docs/bootc/mail.md) |
| 📱 | `runner` | an old phone: Forgejo, the pipelines | [phone](docs/ansible/telephone.md) |

## How a change goes live

```mermaid
flowchart LR
  you(["git push"]) --> forgejo["Forgejo<br/>on the phone"]
  forgejo -->|mirror| github["GitHub<br/>read-only copy"]
  forgejo --> tfplan["terraform-plan"]
  tfplan -.-> tfapply["terraform-apply<br/>by hand"]
  tfapply --> infra["VMs · storage · DNS"]
  forgejo --> build["bootc-build"]
  build -.-> deploy["bootc-deploy<br/>by hand"]
  deploy --> os["the VMs' OS"]
```

Everything goes to Forgejo first; GitHub only gets a copy
([pipelines](docs/pipelines.md)).

## Who owns what

> **What has an API is Terraform's, what is files on a machine is Ansible's.**
> Inside the VMs there is neither: each OS is a bootc image built from git.
> ([0021](docs/decisions/0021-terraform-or-ansible.md))

| | Directory | Owns | Docs |
|:-:|---|---|---|
| 🟣 | [`terraform/`](terraform) | storage, bridges, VMs, firewall rules, public DNS: one state per stack | [terraform](docs/terraform/README.md) |
| 🔴 | [`ansible/`](ansible) | the host's and the phone's own OS, the firewall's first boot | [ansible](docs/ansible/README.md) |
| 🔵 | [`bootc/`](bootc) | the VMs' operating systems | [bootc](docs/bootc/README.md) |
| 🟠 | [`.forgejo/`](.forgejo/workflows) | the pipelines | [pipelines](docs/pipelines.md) |
| 📘 | [`docs/`](docs) | every page about all of the above, and the decisions | [index](docs/README.md) |

Shared facts (networks, VM IDs, addresses, data disks) live once, in
[`terraform/config/homelab.yml`](terraform/config/homelab.yml), and both
Terraform and Ansible read them.

## Data

| | Class | Where | If it is lost |
|:-:|---|---|---|
| 1 | everything built from git | this repository | rebuild it ([rebuild.md](docs/rebuild.md)) |
| 2 | homes, app data, mail | data disks, backed up nightly | restore from backup |
| 3 | Terraform state, secrets | the phone and the controller, **never git** | a copy by hand, off the laptop |

## Start here

```bash
git clone ssh://git@runner.deverenozcan.com:2222/eren.ozcan/ProxmoxHomeLab.git
```

New to the repo: [architecture](docs/architecture.md), then
[the controller](docs/controller.md). A machine died:
[rebuild](docs/rebuild.md).
