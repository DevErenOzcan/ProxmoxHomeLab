# ProxmoxHomeLab

The self-hosted infrastructure behind deverenozcan.com: one Proxmox laptop, a
few VMs on it and an old phone next to it, **all of it as code**. When a machine breaks there should be
no step anyone has to remember; this repository is enough to rebuild the host
and every VM on it from nothing.

## What is where

Two halves describe a VM: `terraform/` the machine around it (CPU, memory,
disks, network), `bootc/` the operating system inside it.

| Directory | What | Tool |
|---|---|---|
| [`terraform/stacks/`](terraform/stacks) | the VMs, the bridges, public DNS, each with its own state | Terraform |
| [`terraform/modules/`](terraform/modules) | what the stacks share: `globals` (the config as Terraform values), `proxmox-vm` (the pattern every VM follows) | Terraform |
| [`bootc/`](bootc/README.md) | the VMs' operating systems: packages, services, settings | bootc, Containerfile |
| [`ansible/proxmox-host/`](ansible/proxmox-host/README.md) | the Proxmox host's own OS: disks, packages, GPU passthrough, its network | Ansible |
| [`ansible/telephone/`](ansible/telephone/README.md) | the phone: Forgejo and the pipelines | Ansible |
| [`ansible/firewall/`](ansible/firewall/README.md) | the firewall's first boot, once: OPNsense's first configuration | Ansible |
| [`terraform/config/homelab.yml`](terraform/config/homelab.yml) | shared facts: networks, VM IDs and addresses, data disks | read by Terraform and Ansible |
| [`docs/`](docs) | the network map, decision records | |

The rule: **what has an API is Terraform's, what is files on a machine is
Ansible's** ([0021](docs/decisions/0021-terraform-or-ansible.md)). Ansible sets
up two machines' own OS, the Proxmox host and the phone, and gives the firewall
the first configuration that opens its API. Inside the VMs there is
neither: each VM's OS is a bootc image defined in git and updated with
`bootc upgrade`.

Each stack is its own Terraform state. A change to the desktop cannot touch
the firewall; a `terraform apply` changes only what is in its own directory.

```
terraform/stacks/
  05-storage/        Proxmox's storages, the data disks, the nightly backup job
  10-network/        bridges vmbr1-vmbr3
  15-firewall/       VM 100, OPNsense
  16-firewall-rules/ what OPNsense does: rules, NAT, WireGuard, DNS, DHCP
  20-desktop/        VM 102, workstation and controller
  30-centos-podman/  VM 110, the apps in the LAN (CentOS + Podman Quadlet)
  40-mail/           VM 120, deverenozcan.com's mail in the DMZ (Postfix, Dovecot, rspamd)
  90-dns/            deverenozcan.com's public DNS records (Cloudflare)
```

## Data classes

| Class | What | Where | If it is lost |
|---|---|---|---|
| 1 | everything rebuilt from git: host setup, VMs, OS images, app definitions | this repository, ghcr.io | rebuild it |
| 2 | state: home directories, app data | data disks on `vmdata` | **restore from backup** |
| 3 | Terraform state and secrets (Proxmox password, tokens) | states of 05, 30, 40 and 90 on the runner phone, the rest on the controller; never in git | needs a copy by hand |

Class 2 is backed up nightly to the `backup` storage; `export-backups` copies
the newest backups to the 32 GB export volume. Class 3 is your
responsibility: the controller's home is on a data disk, so it is backed up
too, but state and secrets also need a copy **off the laptop**.

## Building from nothing

1. **Host:** [ansible/proxmox-host/README.md](ansible/proxmox-host/README.md):
   install Proxmox, then `ansible-playbook site.yml`. The disks'
   volumes are made here; `terraform/stacks/05-storage` then makes the storages,
   the data disks and the backup job.
2. **Bridges and firewall:** `terraform/stacks/10-network`, then
   [ansible/firewall](ansible/firewall/README.md): the VM
   (`terraform/stacks/15-firewall`) from the official OPNsense image, with its
   first configuration from `terraform/config/homelab.yml`. Then rules, DNS and DHCP
   over the API by `terraform/stacks/16-firewall-rules`.
3. **Images:** build the desktop, centos-podman and mail
   images ([bootc/README.md](bootc/README.md)); their qcow2 disks go into the host's `local:import/` (each stack's
   README).
4. **Desktop:** `terraform/stacks/20-desktop`. This VM is the controller; everything
   after it runs from there.
5. **runner:** the phone, plugged into the host, and `ansible/telephone`: the
   repository's home and its pipelines ([its README](ansible/telephone/README.md)).
6. **centos-podman:** `terraform/stacks/30-centos-podman`, where the apps run.
7. **mail:** `terraform/stacks/40-mail`, then `terraform/stacks/90-dns`
   ([its README](terraform/stacks/40-mail/README.md)).

Before the first desktop there is no controller: steps 1-4 run from another
Linux machine (or from the host itself).

## The controller

Everything runs from the desktop VM (`10.10.10.11`, in the LAN segment,
behind the firewall; [0012](docs/decisions/0012-desktop-in-lan.md)). It
reaches the host and the firewall's API through the firewall, so a change
that stops VM 100 cuts the controller off: apply those from the host. The repository lives in its home, which is a data
disk: the checkout, the Terraform states and the secrets survive a rebuilt VM.

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
. .venv/bin/activate
ansible-galaxy collection install -r ansible/proxmox-host/requirements.yml
```

Terraform connects to Proxmox as `root@pam` (passing a PCI device through by
its raw ID is refused to API tokens). The password comes from the
environment, never from a file:

```bash
export PROXMOX_VE_USERNAME=root@pam
read -rs PROXMOX_VE_PASSWORD && export PROXMOX_VE_PASSWORD
```

## Terraform from Forgejo

`05-storage`, `30-centos-podman`, `40-mail` and `90-dns` are planned and applied
by the phone, not from the controller
([`.forgejo/workflows/terraform`](.forgejo/workflows/terraform)):

1. A push that touches `terraform/` runs **terraform-plan**: what would change,
   stack by stack. It changes nothing.
2. **terraform-apply**, by hand from the Actions page, for one stack. A plan
   that deletes or replaces something stops unless the run allows it.

Their states are on the phone, `/var/mnt/runnerdata/terraform-state`; on the
controller `terraform plan` stops there with "Error acquiring the state lock".
Both pipelines need secrets in Forgejo's repository settings:
`PROXMOX_API_TOKEN_ID` (`terraform@pam!terraform_api`) with
`PROXMOX_API_TOKEN_SECRET`, and `CLOUDFLARE_API_TOKEN`. The token has a role of
its own instead of root's password; only `20-desktop` needs that, for the GPU.

- **A new data disk** (`05-storage`) is made over SSH to the host, which the
  phone has no key for: that apply fails there until it has.
- **Without the phone**, work on a copy of the state, and put it back after:

  ```bash
  terraform init -reconfigure -backend-config=path=/path/to/90-dns.tfstate
  ```

- **A stack joins** once it is imported: its `path` in `versions.tf`, its state
  in that directory on the phone (owner 1001, mode 0600), its name in
  `apply.yaml`.

## Where the code lives

In Forgejo on the phone, `https://runner.deverenozcan.com`, reachable from the
LAN ([0020](docs/decisions/0020-forgejo-on-the-runner.md)). Each push runs
`.forgejo/workflows`; Forgejo then copies the repository to GitHub, where
nothing runs. Never push to GitHub directly: the next copy overwrites it.

```bash
git clone ssh://git@runner.deverenozcan.com:2222/eren.ozcan/ProxmoxHomeLab.git
```

## Habits

- Look first: `ansible-playbook --check --diff`, `terraform plan`.
- Versions are pinned: `requirements.txt`, `.terraform.lock.hcl`, image digests.
- Comments explain *why*; what is done can be read from the code.
- No secrets in git: `*.tfvars`, `*.tfstate` and `.env` are ignored.
