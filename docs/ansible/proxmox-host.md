# ansible/proxmox-host - the Proxmox server itself

> **Code:** [`ansible/proxmox-host/`](../../ansible/proxmox-host). Paths and commands below are relative to it.

`pve1`: Proxmox VE 9 on a Ryzen 7 5800H laptop, at `192.168.1.200` on the
home network, node name `pve`. This directory configures the host's own
operating system with Ansible. It creates no VMs, bridges or VM disks; those
are Terraform's ([`terraform/stacks/`](../../terraform/stacks)). The one exception is the **data
disks**, which belong to no VM: Terraform has no resource for them, so they
are created here.

| File | What |
|---|---|
| `site.yml` | the playbook: everything below, in order |
| `host_vars/pve1.yml` | settings specific to this machine |
| `../../terraform/config/homelab.yml` | facts shared with Terraform: networks, VM IDs, data disks |
| `inventory.yml` | how the controller reaches the host: `root@192.168.1.200` over SSH |
| `roles/` | one role per concern (table below) |
| `ansible.cfg`, `requirements.yml` | Ansible settings, the collections the roles need |

| Tag | Role | What it does |
|---|---|---|
| `base` | `pve_repos` | turns the enterprise repositories off and the no-subscription one on; blocks the opt-in 7.3 kernel |
| `base` | `base_packages` | dist-upgrade, build tools, headers for the *running* kernel |
| `storage` | `pve_storage` | the volumes underneath: `backup` and `export` on the Samsung, the LVM-thin pool `vmdata` on the Intel. The storages and data disks on them: [`05-storage`](../../terraform/stacks/05-storage) |
| `backup` | `pve_backup` | the `export-backups` command |
| `network` | `mgmt_route` | the host's route to `10.10.0.0/16` through the firewall's MGMT leg (`10.10.1.1`) |
| `network` | `guest_isolation` | no host IPv6 on the guest bridges; guests in the DMZ cannot see each other |
| `network`, `phone` | `phone_link` | the runner phone's USB network, named `phone0`, as a port of the LAN bridge (`vmbr2`) whenever it is plugged in |
| `gpu` | `gpu_passthrough` | IOMMU on, both GPUs (and the Wi-Fi card) bound to `vfio-pci` |
| `gpu` | `vendor_reset` | the DKMS module for resetting AMD GPUs between VM starts (it does not cover the Cezanne iGPU: see below) |
| `gpu` | `pve_common` | the GRUB/initramfs handlers both GPU roles share |
| `laptop` | `laptop_lid` | keeps the host running with the lid closed |
| `metrics` | `node_exporter` | the laptop's temperatures and battery on `10.10.1.2:9100`, for Prometheus on `centos-podman` only |

## Running it

From this directory, on the controller (the desktop VM), with the repo's
venv active:

```bash
ansible-playbook site.yml --check --diff
```

```bash
ansible-playbook site.yml
```

Look before you apply: `--check --diff` changes nothing and shows what would.
Limit a run with `--tags`, e.g. `--tags storage`.

**A run can reboot the host.** A new kernel, GRUB, a kernel module or the
initramfs makes the last play schedule a reboot one minute later; every VM
goes down with it, **the controller included**. Add
`-e pve_reboot_after_converge=false` to avoid that.

## Disk layout

```
Samsung 512 GB (system)                     Intel 660p 512 GB
  pve VG                                      vmdata VG
    root     96 GB  /                           data  LVM-thin  -> "vmdata"
    swap      8 GB                                vm-9000-desktop-home      200 GB
    data     thin   -> "local-lvm"                vm-9000-desktop-postgres   50 GB
                    OS disks, EFI, cloud-init     ...
    backup  120 GB  /var/lib/pve-backup -> "backup"
    export   32 GB  unmounted, export-backups
```

- **OS disks** (`local-lvm`) are built from images, disposable and not backed
  up (except the firewall's, until its configuration is in code).
- **Data disks** (`vmdata`) persist. They are created from the list in
  `terraform/config/homelab.yml` as `vm-9000-<vm>-<name>`. There is no VM 9000, and
  there must never be one: when Proxmox deletes a VM it deletes only the disks
  carrying that VM's ID, so these are never deleted with any VM. They do not
  show up as VMs in the tree, only under `vmdata` → *VM Disks*.
- **Backups** (`backup`) are on the Samsung, the data they protect on the
  Intel. If one NVMe dies, one of the two is lost, never both.
- **Export** (`export`, 32 GB) is mounted only while `export-backups` runs;
  it holds the newest backup of each VM.

**Warning:** no holder VM protects a data disk. `vmdata` → *VM Disks* →
*Remove*, or `pvesm free`, deletes one in a single irreversible step. The
backups are what covers that.

### Adding a data disk

Add a line to `terraform/config/homelab.yml` → `data_disks.disks`, then:

```bash
terraform -chdir=../../terraform/stacks/05-storage apply
```

The VM's stack then shows the disk being attached in `terraform plan`.

### Growing a data disk

Terraform never grows, shrinks or deletes one. To grow one, raise `size_gb` in
`terraform/config/homelab.yml` first, then grow the disk on the host while it is
attached (the new total size):

```bash
lvextend -L 300G vmdata/vm-9000-desktop-home
```

```bash
qm rescan --vmid 102
```

Then grow the filesystem inside the VM (`resize2fs` / `xfs_growfs`). The
Terraform plan should match the new size and show no change.

## Backups

At 03:00 every night the `homelab-data` job (`terraform/stacks/05-storage`) backs every VM up to the
`backup` storage, **only with the disks whose `backup` flag is on**: OS disks
and data that can be rebuilt (e.g. `postgres`) are left out. The one
exception is the firewall's OS disk: OPNsense's configuration is not in git
yet. zstd compression, snapshot mode (the VM keeps running; the guest agent
freezes its filesystems for that moment), 7 daily and 4 weekly kept.

To copy onto the export volume, on the host:

```bash
export-backups --dry-run
```

```bash
export-backups
```

The newest backup of each VM is copied and older ones are removed; if they
do not fit, nothing changes.

## Building it from nothing

### 1. Firmware

In the laptop's firmware setup, turn on CPU virtualization (AMD SVM) and the
IOMMU. GPU passthrough needs both.

### 2. Installing Proxmox VE

Boot the Proxmox VE 9 installer:

| Prompt | Answer |
|---|---|
| Target disk | the **Samsung 512 GB**, ext4 |
| Advanced: `swapsize` / `maxroot` | `8` / `96` |
| Advanced: `minfree` | `160`: left free for the `backup` and `export` volumes |
| Hostname (FQDN) | `pve.deverenozcan.com` (the installer's default name): `pve` is the node name Terraform expects |
| Management interface | `nic0` (Realtek RTL8111), the only wired NIC |
| IP | `192.168.1.200/24` |
| Gateway / DNS | `192.168.1.1` / `192.168.1.1` |

**Leave the Intel 660p out of the installer.** It becomes `vmdata`, and on a
reinstalled host it already carries the data disks.

### 3. Let the controller in

```bash
ssh-copy-id root@192.168.1.200
```

### 4. Converge the host

```bash
ansible-playbook site.yml --check --diff
```

On a fresh install the dry run reports most tasks as changed, and
`base_packages` and `vendor_reset` print notes instead of failing (a dry run
never writes the repositories). Then in two steps, repositories and packages
first (vendor-reset's DKMS build needs the kernel headers they bring):

```bash
ansible-playbook site.yml --tags base
```

```bash
ansible-playbook site.yml
```

### 5. The Intel disk

The role only uses a disk that is **blank** or already `vmdata`'s physical
volume; anything else stops it, and it never wipes anything. A disk used
before needs a deliberate wipe. **Look at what is on it first**, and wipe
only if it can go:

```bash
lsblk -f /dev/disk/by-id/nvme-INTEL_SSDPEKNW512GZL_PHKA215401EP512A
```

```bash
wipefs -a /dev/disk/by-id/nvme-INTEL_SSDPEKNW512GZL_PHKA215401EP512A
```

Then `--tags storage`, and `terraform apply` in `terraform/stacks/05-storage`.

### 6. Check it

```bash
grep -o 'amd_iommu=on iommu=pt' /proc/cmdline
lspci -nnk -s 01:00.0 | grep 'driver in use'      # vfio-pci
dkms status -m vendor-reset                       # installed for the running kernel
nft list table bridge guest_isolation             # one rule, vmbr3 (DMZ)
ip route get 10.10.10.11                          # via 10.10.1.1 dev vmbr1
pvesm status                                      # local, local-lvm, backup, vmdata
pvesm list vmdata                                 # the data disks
pvesh get /cluster/backup                         # the homelab-data job
```

A second `ansible-playbook site.yml` should change nothing (apart from the
dist-upgrade when new packages are out).

## Versions

Proxmox VE 9.2 (pve-manager 9.2.21) on the 7.0 kernel series, as of
2026-12-06. Upgrading to 9.3 is low risk and comes with the usual run (its
dist-upgrade). The opt-in 7.3 kernel is blocked by an APT pin
(`pve_repos_blocked_packages`): vendor-reset's DKMS build is only known to
work on 7.0 ([docs/decisions/0010](../decisions/0010-proxmox-version.md)).

## GPU passthrough

- The APU's `06:00` goes to the desktop **function by function**, never as
  "All Functions": with every function in the VM, vfio resets the bridge
  (`00:08.1`) and nothing on `06:00` answers again until the host reboots.
  The USB controllers (`06:00.3`, `.4`) stay here; the desktop gets single
  ports ([docs/decisions/0008](../decisions/0008-gpu-passthrough-per-function.md)).
- **Reboot the host before the iGPU goes to another VM.** It cannot be reset
  (vendor-reset does not cover Cezanne); a second VM finds it in the state
  the first left. Restarting the same VM is fine.

## Good to know

- **What `--check` cannot tell you.** A dry run never writes the
  repositories, so packages look missing; the roles print a note instead of
  failing. On a fresh host, before `vmdata` exists, the data disks cannot be
  listed, so all of them look about to be created.
- **Strings that land on the host are not cosmetic.** The roles' file headers
  go into the files they write; a change to a GPU file means a new initramfs
  and a reboot. Do not change `ansible_managed` either.
- **No `proxmox-default-headers`.** It follows PVE's default kernel, not the
  running one.
- **No `vfio_virqfd`.** It was folded into `vfio` in kernel 6.2.
- **The host's only address behind the firewall is `10.10.1.2` on MGMT
  (`vmbr1`), where nothing but the firewall lives.** No address on `vmbr2`
  or `vmbr3`, IPv6 link-local included: with one, every guest would reach
  the host's 22, 8006 and 111 without crossing the firewall. There is no host
  firewall (no `pve_firewall` role): as long as the host is reachable from
  the home network, anything can be fixed from there, and the OPNsense VM
  can be rebuilt from scratch.
- **Facts are only under `ansible_facts`** (`inject_facts_as_vars` is off).
