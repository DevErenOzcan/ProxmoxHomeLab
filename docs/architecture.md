# Architecture

The self-hosted infrastructure behind deverenozcan.com: one Proxmox laptop, a
few VMs on it and an old phone next to it, all of it as code. This page is the
map; each part has its own page under [ansible/](ansible/README.md),
[bootc/](bootc/README.md) and [terraform/](terraform/README.md).

## The machines

| Machine | What | Where | Page |
|---|---|---|---|
| `pve1` | Proxmox VE 9 on a Ryzen 7 5800H laptop, 32 GB RAM, two 512 GB NVMe | home network, `192.168.1.200` | [ansible/proxmox-host](ansible/proxmox-host.md) |
| VM 100 `firewall` | OPNsense: every packet between the home network and the lab | WAN `192.168.1.201`, gateway of each segment | [15-firewall](terraform/15-firewall.md), [16-firewall-rules](terraform/16-firewall-rules.md) |
| VM 102 `desktop` | the workstation and the controller, GPU passed through | LAN `10.10.10.11` | [20-desktop](terraform/20-desktop.md), [bootc/desktop](bootc/desktop.md) |
| VM 110 `centos-podman` | the apps, and Traefik in front of the lab's web pages | LAN `10.10.10.30` | [30-centos-podman](terraform/30-centos-podman.md), [bootc/centos-podman](bootc/centos-podman.md) |
| VM 120 `mail` | deverenozcan.com's mail | DMZ `10.10.20.20` | [40-mail](terraform/40-mail.md), [bootc/mail](bootc/mail.md) |
| `runner` | an old phone: Forgejo, the pipelines | LAN `10.10.10.20`, over USB | [ansible/telephone](ansible/telephone.md) |

## The network

The laptop has one wired NIC, so the firewall is a router on a stick: its WAN
leg is on the home network, and it has one leg on each internal bridge. The
bridges have no physical port; the only way in or out is the firewall
([0013](decisions/0013-network-model-2026-12.md)). Every rule is on the
[network map](network/network-map-2026-12.html).

```mermaid
flowchart TB
  internet((Internet)) --- router["Home router · 192.168.1.1"]
  router -->|"25 465 587 993 → mail"| wan

  subgraph home ["Home network · vmbr0 · 192.168.1.0/24"]
    router
    hostip["pve1 · .200"]
    wan["firewall WAN · .201"]
  end

  wan --- fw{{"OPNsense · VM 100"}}

  fw --- mgmt
  fw --- lan
  fw --- dmz

  subgraph mgmt ["MGMT · vmbr1 · 10.10.1.0/24"]
    hostmgmt["pve1 · .2"]
  end

  subgraph lan ["LAN · vmbr2 · 10.10.10.0/24"]
    desk["desktop · .11"]
    phone["runner phone · .20"]
    pod["centos-podman · .30"]
  end

  subgraph dmz ["DMZ · vmbr3 · 10.10.20.0/24"]
    mail["mail · .20"]
  end
```

- The host's only address behind the firewall is `10.10.1.2` on MGMT; it has
  none on the LAN or the DMZ, so no guest reaches it without crossing the
  firewall.
- The desktop is the controller: it reaches the host and the firewall's API
  through the firewall. A change that stops VM 100 cuts it off.
- The phone's USB network is a port of the LAN bridge
  (role `phone_link` on the host).
- Guests in the DMZ cannot see each other (role `guest_isolation`).

## Who owns what

The rule: **what has an API is Terraform's, what is files on a machine is
Ansible's** ([0021](decisions/0021-terraform-or-ansible.md)). Inside the VMs
there is neither: each VM's OS is a bootc image built from git and updated
with `bootc upgrade` ([0001](decisions/0001-bootc-everywhere.md)).

```mermaid
flowchart LR
  cfg[/"terraform/config/homelab.yml<br/>networks · VM IDs · addresses · data disks"/]

  subgraph ans ["Ansible · files on a machine"]
    a1["proxmox-host<br/>the host's own OS"]
    a2["telephone<br/>the phone: Forgejo, runners"]
    a3["firewall<br/>OPNsense's first boot, once"]
  end

  subgraph tf ["Terraform · has an API"]
    t1["stacks/<br/>storage, bridges, VMs,<br/>firewall rules"]
  end

  subgraph bc ["bootc · inside the VMs"]
    b1["images<br/>desktop · centos-podman · mail"]
  end

  cfg --> ans
  cfg --> tf
  tf -->|"creates the VM from the qcow2"| bc
```

| Directory | What | Tool |
|---|---|---|
| [`terraform/stacks/`](../terraform/stacks) | storage, bridges, VMs, firewall rules; each its own state | Terraform |
| [`terraform/modules/`](../terraform/modules) | `globals` (the config as Terraform values), `proxmox-vm` (the pattern every VM follows) | Terraform |
| [`terraform/config/homelab.yml`](../terraform/config/homelab.yml) | the shared facts | read by Terraform and Ansible |
| [`bootc/`](../bootc) | the VMs' operating systems: packages, services, settings | bootc, Containerfile |
| [`ansible/proxmox-host/`](../ansible/proxmox-host) | the host's OS: disks, packages, GPU passthrough, its network | Ansible |
| [`ansible/telephone/`](../ansible/telephone) | the phone: Forgejo and the runners | Ansible |
| [`ansible/firewall/`](../ansible/firewall) | the firewall's first configuration, which opens its API | Ansible |
| [`.forgejo/workflows/`](../.forgejo/workflows) | the pipelines ([pipelines.md](pipelines.md)) | Forgejo Actions |

Each stack is its own Terraform state: a change to the desktop cannot touch
the firewall, and `terraform apply` changes only what is in its own directory.

## Data classes

```mermaid
flowchart LR
  c1["1 · rebuilt from git<br/>host setup, VMs, images, app definitions"]
  c2["2 · state<br/>homes, app data, mail"]
  c3["3 · Terraform state and secrets"]
  c1 -->|lost| r1["rebuild it"]
  c2 -->|lost| r2["restore from backup"]
  c3 -->|lost| r3["a copy by hand, off the laptop"]
```

| Class | What | Where | If it is lost |
|---|---|---|---|
| 1 | everything rebuilt from git | this repository, the image registry | rebuild it |
| 2 | home directories, app data, mail | data disks on `vmdata` | **restore from backup** |
| 3 | Terraform state and secrets | states of 05, 16, 30, 40 on the phone, the rest on the controller; never in git | needs a copy by hand |

Class 2 is backed up every night to the `backup` storage, on the other NVMe
than the data ([0005](decisions/0005-backup-layout.md));
`export-backups` copies the newest of each VM to the 32 GB export volume. Data
disks belong to no VM, so deleting a VM never deletes its data
([0004](decisions/0004-independent-data-disks.md)). Class 3 is your
responsibility: nothing on the phone is backed up.

## Disks

```
Samsung 512 GB (system)                     Intel 660p 512 GB
  pve VG                                      vmdata VG
    root     96 GB  /                           data  LVM-thin  -> "vmdata"
    swap      8 GB                                vm-9000-desktop-home      200 GB
    data     thin   -> "local-lvm"                vm-9000-desktop-postgres   50 GB
                    OS disks, EFI, cloud-init     vm-9000-mail-mail          20 GB
    backup  120 GB  /var/lib/pve-backup -> "backup"
    export   32 GB  unmounted, export-backups
```

Details: [ansible/proxmox-host, "Disk layout"](ansible/proxmox-host.md#disk-layout).
