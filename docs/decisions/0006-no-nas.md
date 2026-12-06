# 0006 - No NAS; every VM gets its own block disks

**Status:** Accepted, 2026-12-04

## Context

Should the disks be shared through a storage VM (TrueNAS, OpenMediaVault)
over NFS/SMB, or should each VM manage its own?

## Decision

Each VM gets its own virtual disks from Proxmox; the guest OS formats and
mounts them ([0004](0004-independent-data-disks.md)). No NAS.

## Consequences

- No dependency on the network or another VM; one VM's disk cannot affect
  another's; Proxmox backups and snapshots work directly.
- On a single host a NAS VM would cost extra RAM (8 GB+ with ZFS) and be a
  single point of failure; databases, Samba AD and mail directories misbehave
  on NFS.
- Two VMs cannot share the same data. If that is ever really needed, only that
  directory is shared, over NFS or virtiofs.
