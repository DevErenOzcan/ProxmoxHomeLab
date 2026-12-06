# 0010 - Proxmox VE: 9.2 now, 9.3 when convenient, no opt-in 7.3 kernel

**Status:** Accepted, 2026-12-06

## Context

The host runs Proxmox VE 9.2 (pve-manager 9.2.21) on the 7.0 kernel series.
9.3 is out; it keeps the 7.0 kernel and moves QEMU from 11.0 to 11.1. An
opt-in 7.3 kernel is offered alongside it.

The host depends on an out-of-tree module, vendor-reset, built with DKMS
(`bootstrap/proxmox-host`, role `vendor_reset`). It needs source patches for
newer kernels, and a kernel it does not build for is only noticed at the next
reboot.

## Decision

- Upgrading to **9.3 is low risk** and done whenever convenient, with the
  usual `ansible-playbook site.yml` (its dist-upgrade).
- The **opt-in 7.3 kernel is not installed.** The `pve_repos` role blocks
  `proxmox-kernel-7.3*` and `proxmox-headers-7.3*` with an APT pin
  (`pve_repos_blocked_packages`).

## Consequences

- A newer kernel is a deliberate step: empty the block list, then check that
  vendor-reset builds (`dkms status`) before rebooting.
- Revisit when 7.3 (or later) becomes PVE's default kernel.
