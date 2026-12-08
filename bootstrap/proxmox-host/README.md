# bootstrap/proxmox-host - the Proxmox server itself

`pve1`: Proxmox VE 9 on a Ryzen 7 5800H laptop, at `192.168.1.200` on the
home network, node name `pve`. This directory configures the host's own
operating system with Ansible. It creates no VMs, bridges or VM disks; those
are Terraform's ([`stacks/`](../../stacks)). The one exception is the **data
disks**, which belong to no VM: Terraform has no resource for them, so they
are created here.

| File | What |
|---|---|
| `site.yml` | the playbook: everything below, in order |
| `host_vars/pve1.yml` | settings specific to this machine |
| `../../config/homelab.yml` | facts shared with Terraform: networks, VM IDs, data disks |
| `inventory.yml` | how the controller reaches the host: `root@192.168.1.200` over SSH |
| `roles/` | one role per concern (table below) |
| `ansible.cfg`, `requirements.yml` | Ansible settings, the collections the roles need |

| Tag | Role | What it does |
|---|---|---|
| `base` | `pve_repos` | turns the enterprise repositories off and the no-subscription one on; blocks the opt-in 7.3 kernel |
| `base` | `base_packages` | dist-upgrade, build tools, headers for the *running* kernel |
| `storage` | `pve_storage` | `local`'s content types; `backup` and `export` volumes on the Samsung; LVM-thin `vmdata` on the Intel; the data disks |
| `backup` | `pve_backup` | the nightly backup job; the `export-backups` command |
| `network` | `guest_isolation` | no host IPv6 on the guest bridges; guests in the DMZ and LAB cannot see each other |
| `firewall` | `pve_firewall` | the host's firewall: GUI and SSH only from the machines that manage it. **Off by default.** |
| `gpu` | `gpu_passthrough` | IOMMU on, both GPUs (and the Wi-Fi card) bound to `vfio-pci` |
| `gpu` | `vendor_reset` | the DKMS module for resetting AMD GPUs between VM starts (it does not cover the Cezanne iGPU: see below) |
| `gpu` | `pve_common` | the GRUB/initramfs handlers both GPU roles share |
| `laptop` | `laptop_lid` | keeps the host running with the lid closed |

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
  `config/homelab.yml` as `vm-9000-<vm>-<name>`. There is no VM 9000, and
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

Add a line to `config/homelab.yml` → `data_disks.disks`, then:

```bash
ansible-playbook site.yml --tags storage --check --diff
```

```bash
ansible-playbook site.yml --tags storage
```

The VM's stack then shows the disk being attached in `terraform plan`.

### Growing a data disk

The role never grows or shrinks a disk. To grow one, raise `size_gb` in
`config/homelab.yml` first, then grow the disk on the host while it is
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

At 03:00 every night the `homelab-data` job backs every VM up to the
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

## The host's firewall

The `pve_firewall` role writes `/etc/pve/firewall/cluster.fw`: the GUI (8006)
and SSH (22) only from the firewall VM's WAN (`.201`), which the LAN segment
is NATed behind; the firewall lets only the desktop through to the host
([docs/decisions/0013](../../docs/decisions/0013-host-only-from-desktop.md)).
Every device on the home network is kept out.

**Off by default** (`pve_firewall_enabled: false`). A wrong address locks the
controller out of the host, and the only way back in is the laptop's own
keyboard: `pve-firewall stop`. Before turning it on:

1. Confirm the desktop reaches the host as `192.168.1.201` (`ss -tn` on the
   host while an SSH session from the desktop is open).
2. Have a console on the host (the laptop's screen) ready.
3. Set `pve_firewall_enabled: true` in `host_vars/pve1.yml`, then
   `--tags firewall`.
4. Try `https://192.168.1.200:8006` and SSH from the desktop; confirm another
   device cannot reach them.

Not verified: Proxmox's built-in management rules use the `local_network`
alias, which this file narrows to the host itself. That this has no other
effect (single node, no cluster) is assumed, not tested.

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

Then `--tags storage`.

### 6. Check it

```bash
grep -o 'amd_iommu=on iommu=pt' /proc/cmdline
lspci -nnk -s 01:00.0 | grep 'driver in use'      # vfio-pci
dkms status -m vendor-reset                       # installed for the running kernel
nft list table bridge guest_isolation             # two rules, vmbr2 and vmbr3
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
work on 7.0 ([docs/decisions/0010](../../docs/decisions/0010-proxmox-version.md)).

## GPU passthrough

- The APU's `06:00` goes to the desktop **function by function**, never as
  "All Functions": with every function in the VM, vfio resets the bridge
  (`00:08.1`) and nothing on `06:00` answers again until the host reboots.
  The USB controllers (`06:00.3`, `.4`) stay here; the desktop gets single
  ports ([docs/decisions/0008](../../docs/decisions/0008-gpu-passthrough-per-function.md)).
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
- **The host has no address on `vmbr1`-`vmbr3`, IPv6 link-local included.**
  With one, every guest would reach the host's 22, 8006 and 111 without
  crossing the firewall.
- **Facts are only under `ansible_facts`** (`inject_facts_as_vars` is off).
