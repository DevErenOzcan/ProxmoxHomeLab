# 0004 - Data disks are named and independent of VMs

**Status:** Accepted, 2026-12-04

## Context

Proxmox has no standalone disk object: every disk belongs to a VM ID, and
deleting a VM deletes every disk carrying that ID. Terraform recreates a VM
on some changes; the data must not go with it. The old setup solved this with
"holder" VMs that never started (9102, 9120, ...), which crowded the tree
with fake VMs.

## Decision

- Data disks are created by the host's Ansible from one list in
  `terraform/config/homelab.yml` as `vm-9000-<vm>-<name>`. There is no VM 9000; IDs
  9000-9999 are off limits for VMs (the Terraform module refuses them too).
- Terraform attaches each disk to its VM by path and passes its name as the
  disk's serial.
- Inside the VM the disk is `/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_<name>`;
  a blank one gets a filesystem once, and it is mounted at `/var/mnt/<name>`
  (the desktop's `home` at `/var/home`).
- Each app's state is on its own disk. Docker's own data (images, layers)
  stays on the OS disk; it can be pulled again.

## Consequences

- Only real VMs in the tree; the disks are under `vmdata` → *VM Disks*.
- **No deletion lock from a holder VM:** *Remove* or `pvesm free` deletes a
  data disk in one step. The backups cover that ([0005](0005-backup-layout.md)).
- At most ~30 SCSI disks per VM.
- `vmdata` is LVM-thin: disks take only what has been written.
