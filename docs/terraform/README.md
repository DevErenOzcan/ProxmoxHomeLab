# terraform - what has an API

> **Code:** [`terraform/`](../../terraform): `stacks/` (one state each), `modules/` (shared), `config/homelab.yml` (the facts).

Every stack is its own Terraform state: a change to the desktop cannot touch
the firewall, and an apply changes only what is in its own directory. The
numbers are the order they are built in.

```mermaid
flowchart LR
  s05["05-storage<br/>storages · data disks · backup job"]
  s10["10-network<br/>vmbr1-3"]
  s15["15-firewall<br/>VM 100"]
  s16["16-firewall-rules<br/>rules · NAT · DNS · DHCP"]
  s20["20-desktop<br/>VM 102"]
  s30["30-centos-podman<br/>VM 110"]
  s40["40-mail<br/>VM 120"]
  s90["90-dns<br/>Cloudflare"]
  s05 --> s10 --> s15 --> s16 --> s20 --> s30 --> s40 --> s90
```

| Stack | What | Applied | State |
|---|---|---|---|
| `05-storage` | Proxmox's storages, the data disks, the nightly backup job | Forgejo | phone |
| [`10-network`](10-network.md) | bridges `vmbr1`-`vmbr3` | controller | none yet: import first |
| [`15-firewall`](15-firewall.md) | VM 100, OPNsense; how remote access works | controller | none yet: import first |
| [`16-firewall-rules`](16-firewall-rules.md) | what OPNsense does: aliases, rules, NAT, WireGuard, DNS, DHCP | controller | controller |
| [`20-desktop`](20-desktop.md) | VM 102, workstation and controller | controller, `root@pam` | none yet: import first |
| [`30-centos-podman`](30-centos-podman.md) | VM 110, the apps in the LAN | Forgejo | phone |
| [`40-mail`](40-mail.md) | VM 120, the mail server in the DMZ | Forgejo | phone |
| [`90-dns`](90-dns.md) | deverenozcan.com's public DNS records | Forgejo | phone |

`05-storage` has no page of its own: its storages and disks are described with
the host ([ansible/proxmox-host, "Disk layout"](../ansible/proxmox-host.md#disk-layout)).
How Forgejo plans and applies: [pipelines](../pipelines.md#terraform-plan-and-apply).

## Modules and config

- [`modules/globals`](../../terraform/modules/globals): `homelab.yml` as
  Terraform values, for every stack.
- [`modules/proxmox-vm`](../../terraform/modules/proxmox-vm): the pattern
  every VM follows (q35, its OS disk from a qcow2, its data disks).
- [`config/homelab.yml`](../../terraform/config/homelab.yml): networks, VM IDs
  and addresses, data disks, mail, remote access. Ansible reads it too.
