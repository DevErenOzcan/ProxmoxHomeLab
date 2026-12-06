# 0001 - Every VM's OS is a bootc image

**Status:** Accepted, 2026-12-04

## Context

Operating systems should be immutable and defined in git. When a VM breaks
there should be no step to remember; as long as the user's data is kept
apart, the OS can be rebuilt at any moment. In the old setup the Ubuntu
desktop was configured with Ansible: every change made by hand was either
lost at the next install or drifted from git.

## Decision

Every VM's OS is a bootc image built from a Containerfile under `images/`. CI
builds it and pushes it to ghcr; the VM follows with `bootc upgrade` and goes
back with `bootc rollback`. No Ansible inside the VMs. What is specific to a
VM (address, user, key) is not in the image but in cloud-init, or in a profile
in the image bound to the VM's MAC.

## Consequences

- The OS's whole history is git history; the image of any commit is one
  `bootc switch` away.
- `/usr` is read-only; a system change not in the image does not last. `/etc`
  and `/var` stay writable.
- Every change needs a CI build and a reboot. Things that change often (the
  apps) therefore live in a separate layer: [0003](0003-apps-podman-quadlet.md).
- The host itself (Proxmox) is not bootc; it stays in Ansible.
