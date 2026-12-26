# Building from nothing

When a machine breaks there should be no step anyone has to remember: this
order rebuilds the host and every VM on it. Each step's page has the details.

```mermaid
flowchart TB
  s1["1 · Host<br/>Proxmox install + ansible/proxmox-host<br/>then 05-storage"]
  s2["2 · Bridges and firewall<br/>10-network → ansible/firewall → 16-firewall-rules"]
  s3["3 · Images<br/>bootc qcow2 into local:import/"]
  s4["4 · Desktop<br/>20-desktop: the controller"]
  s5["5 · Runner phone<br/>ansible/telephone"]
  s6["6 · centos-podman<br/>30-centos-podman"]
  s7["7 · Mail<br/>40-mail, public DNS"]
  s1 --> s2 --> s3 --> s4 --> s5 --> s6 --> s7
  s4 -. "from here on,<br/>runs from the desktop" .- s5
```

Before the first desktop there is no controller: steps 1 to 4 run from another
Linux machine (or from the host itself).

| Step | What | Page |
|---|---|---|
| 1 | Install Proxmox, then `ansible-playbook site.yml`. The disks' volumes are made here; `terraform/stacks/05-storage` then makes the storages, the data disks and the backup job. | [ansible/proxmox-host](ansible/proxmox-host.md#building-it-from-nothing) |
| 2 | `terraform/stacks/10-network`, then the firewall VM from the official OPNsense image with its first configuration from `homelab.yml`. Then rules, DNS and DHCP over the API. | [10-network](terraform/10-network.md), [ansible/firewall](ansible/firewall.md), [16-firewall-rules](terraform/16-firewall-rules.md) |
| 3 | Build the desktop, centos-podman and mail images; their qcow2 disks go into the host's `local:import/`. | [bootc](bootc/README.md#a-disk-for-a-new-vm) |
| 4 | `terraform/stacks/20-desktop`. This VM is the controller. | [20-desktop](terraform/20-desktop.md#building-from-nothing), [controller](controller.md) |
| 5 | The phone, plugged into the host, and `ansible/telephone`: the repository's home and its pipelines. | [ansible/telephone](ansible/telephone.md#building-from-nothing) |
| 6 | `terraform/stacks/30-centos-podman`, where the apps run. | [30-centos-podman](terraform/30-centos-podman.md#building-from-nothing) |
| 7 | `terraform/stacks/40-mail`, the mail image's first boot, then the public DNS records by hand, if they changed. | [40-mail](terraform/40-mail.md#building-from-nothing), [bootc/mail](bootc/mail.md#first-boot), [DNS](dns.md) |

Once the phone is up, steps 1 (`05-storage`), 6 and 7 apply from Forgejo
instead ([pipelines](pipelines.md#terraform-plan-and-apply)).

Data disks survive a rebuilt host if the Intel NVMe does: leave it out of the
Proxmox installer, and an attached old disk is mounted as it is. Otherwise
restore class 2 from the backups ([architecture](architecture.md#data-classes)).
