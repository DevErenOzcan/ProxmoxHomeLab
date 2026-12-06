# 0002 - Desktop: Bluefin DX (nvidia-open)

**Status:** Accepted, 2026-12-04

## Context

The desktop VM is a GPU-passthrough workstation and the controller for the
whole setup. Ubuntu was thought to be slow, and CachyOS was proposed.
Measurements showed the slowness came from RAM, not the distribution: 8 GB of
RAM, no swap, and the apps (browser, editor, Claude) holding ~6.8 GB of it
(see zram, MGLRU). On top of that, the NVIDIA module had not been installed
for a new kernel.

Requirements: immutable, runs cleanly as a KVM guest on Proxmox, a GPU usable
for general work (not gaming).

## Decision

Universal Blue's `bluefin-dx-nvidia-open` image, with our own Containerfile
on top.

- **Not CachyOS:** not immutable, no bootc image; most of its speed is
  zram/sysctl tuning that works on any distribution.
- **Not Ubuntu:** no official bootc image; Ubuntu Core Desktop is not ready.
- **Not Bazzite:** gaming-focused.
- **Not Aurora (KDE):** GNOME has wider test coverage on KVM, a mature
  built-in RDP server, and uses ~300 MB less RAM.

## Consequences

- The NVIDIA module ships ready and signed in the image; kernel/module
  mismatches are the image builders' problem.
- Secure Boot is off in the VM, so Universal Blue's key does not have to be
  enrolled by hand on every new VM.
- Claude Desktop officially supports Debian/Ubuntu; it needs a Flatpak or a
  community package.
- RAM went up to 12 GB and zram was added.
