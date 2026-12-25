# ProxmoxHomeLab

The self-hosted infrastructure behind deverenozcan.com: one Proxmox laptop, a
few VMs on it and an old phone next to it, **all of it as code**. When a machine breaks there should be
no step anyone has to remember; this repository is enough to rebuild the host
and every VM on it from nothing.

## What is where

| Directory | What | Tool |
|---|---|---|
| [`config/homelab.yml`](config/homelab.yml) | shared facts: networks, VM IDs and addresses, data disks | read by Ansible and Terraform |
| [`bootstrap/proxmox-host/`](bootstrap/proxmox-host/README.md) | the Proxmox host's own OS: storage, backups, GPU passthrough, host firewall | Ansible |
| [`modules/`](modules) | Terraform modules: `globals` (the config as Terraform values), `proxmox-vm` (the pattern every VM follows) | Terraform |
| [`stacks/`](stacks) | the VMs and bridges, each with its own state; `50-runner` is the phone's playbook | Terraform, Ansible |
| [`images/`](images) | the VMs' operating systems: bootc images, on ghcr.io and mirrored by the runner | Containerfile, GitHub Actions |
| [`tools/`](tools) | small commands run by hand on the host or the controller; `tools/opnsense` builds the firewall's first-boot configuration; `tools/semaphore` runs Semaphore UI on the desktop | bash, Python |
| [`docs/`](docs) | the network map, decision records | |

The rule: **whatever Terraform can do lives in Terraform**; Ansible only
configures the host's own OS (packages, GRUB, vfio, LVM), over its API
the firewall's rules, DNS and DHCP (`stacks/15-firewall/opnsense`), and the
phone, which is no VM (`stacks/50-runner`). There is no Ansible
inside the VMs: each VM's OS is a bootc image defined in git and updated with
`bootc upgrade`.

Each stack is its own Terraform state. A change to the desktop cannot touch
the firewall; a `terraform apply` changes only what is in its own directory.

```
stacks/
  10-network/        bridges vmbr1-vmbr3
  15-firewall/       VM 100, OPNsense (+ opnsense/: its rules over the API)
  20-desktop/        VM 102, workstation and controller
  30-centos-podman/  VM 110, the apps in the LAN (CentOS + Podman Quadlet)
  40-mail/           VM 120, deverenozcan.com's mail in the DMZ (Postfix, Dovecot, rspamd)
  50-runner/         the phone (Ansible): Forgejo, for the lab's CI/CD
  90-dns/            deverenozcan.com's public DNS records (Cloudflare)
```

## Data classes

| Class | What | Where | If it is lost |
|---|---|---|---|
| 1 | everything rebuilt from git: host setup, VMs, OS images, app definitions | this repository, ghcr.io | rebuild it |
| 2 | state: home directories, app data | data disks on `vmdata` | **restore from backup** |
| 3 | Terraform state and secrets (Proxmox password, tokens) | only on the controller, never in git | needs a copy by hand |

Class 2 is backed up nightly to the `backup` storage; `export-backups` copies
the newest backups to the 32 GB export volume. Class 3 is your
responsibility: the controller's home is on a data disk, so it is backed up
too, but state and secrets also need a copy **off the laptop**.

## Building from nothing

1. **Host:** [bootstrap/proxmox-host/README.md](bootstrap/proxmox-host/README.md):
   install Proxmox, then `ansible-playbook site.yml`. Storage, data disks and
   the backup job are created here.
2. **Bridges and firewall:** `stacks/10-network`, then `stacks/15-firewall`:
   the official OPNsense image, `config.xml` generated from
   `config/homelab.yml` and imported at first boot, then rules, DNS and DHCP
   over the API ([its README](stacks/15-firewall/README.md)).
3. **Images:** GitHub Actions builds the desktop, centos-podman and mail
   images; their qcow2 disks go into the host's `local:import/` (each stack's
   README).
4. **Desktop:** `stacks/20-desktop`. This VM is the controller; everything
   after it runs from there.
5. **runner:** the phone, plugged into the host, and `stacks/50-runner`: the
   repository's home and its pipelines ([its README](stacks/50-runner/README.md)).
6. **centos-podman:** `stacks/30-centos-podman`, where the apps run.
7. **mail:** `stacks/40-mail`, then `stacks/90-dns`
   ([its README](stacks/40-mail/README.md)).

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
ansible-galaxy collection install -r bootstrap/proxmox-host/requirements.yml
```

Terraform connects to Proxmox as `root@pam` (passing a PCI device through by
its raw ID is refused to API tokens). The password comes from the
environment, never from a file:

```bash
export PROXMOX_VE_USERNAME=root@pam
read -rs PROXMOX_VE_PASSWORD && export PROXMOX_VE_PASSWORD
```

## Where the code lives

In Forgejo on the phone, `https://runner.deverenozcan.com`, reachable from the
LAN ([0020](docs/decisions/0020-forgejo-on-the-runner.md)). Each push runs
`.forgejo/workflows`; Forgejo then copies the repository to GitHub, which still
builds the OS images (`.github/workflows`). Never push to GitHub directly: the
next copy overwrites it.

```bash
git clone ssh://git@runner.deverenozcan.com:2222/eren.ozcan/ProxmoxHomeLab.git
```

## Habits

- Look first: `ansible-playbook --check --diff`, `terraform plan`.
- Versions are pinned: `requirements.txt`, `.terraform.lock.hcl`, image digests.
- Comments explain *why*; what is done can be read from the code.
- No secrets in git: `*.tfvars`, `*.tfstate` and `.env` are ignored.
