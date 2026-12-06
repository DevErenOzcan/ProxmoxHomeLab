# 0005 - Backup layout: data on the Intel, backups on the Samsung

**Status:** Accepted, 2026-12-04

## Context

The old setup had no backups at all; the data was a single copy on one
laptop. The host has two NVMe disks. Wanted: compressed backups kept
somewhere separate, with no live volumes on it, and copyable on demand to a
separate 32 GB area.

## Decision

| Disk | What |
|---|---|
| Samsung | Proxmox, OS disks (`local-lvm`), `backup` (120 GB, vzdump), `export` (32 GB, unmounted) |
| Intel | `vmdata`: data disks only |

- At 03:00 every night vzdump backs every VM up to `backup`, only with the
  disks whose backup flag is on (OS disks and rebuildable data left out).
  zstd, snapshot mode, 7 daily + 4 weekly.
- `export-backups` copies the newest backup of each VM to the `export`
  volume, which is mounted only while it runs.

## Consequences

- Data and its backup are on different physical disks: if one NVMe dies,
  one of the two is lost.
- `export` is on the same disk as the backups; it does not protect against
  losing the whole laptop. For that, the export has to be copied off the
  laptop (USB).
- 32 GB holds critical data only; large rebuildable data (e.g. the reference
  database) is not backed up, its source (the dump) is.
- Terraform state and secrets are in the controller's home, so they are
  backed up, but they also need a copy off the laptop.
