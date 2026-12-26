# terraform/stacks/20-desktop - VM 102

> **Code:** [`terraform/stacks/20-desktop/`](../../terraform/stacks/20-desktop). Paths and commands below are relative to it.

The workstation and controller. Its OS comes from the
[`bootc/desktop`](../bootc/desktop.md) image; this stack defines
only the VM's hardware:

- q35 + OVMF, Secure Boot off, 8 cores, 12 GB RAM
- the iGPU (primary display), the RTX 3050 Ti, the iGPU's other functions and
  8 USB ports passed through, **function by function**: never `06:00` as
  "All Functions", which takes the host's USB controllers and leaves the APU
  dead until a host reboot
  ([docs/decisions/0008](../decisions/0008-gpu-passthrough-per-function.md))
- a 60 GB OS disk (`local-lvm`, not backed up), data disks `home` (200 GB,
  backed up) and `postgres` (50 GB, not backed up)
- in the LAN segment (`vmbr2`) with a pinned MAC; the image's
  NetworkManager profile sets the IP (`10.10.10.11`). Its gateway is the
  firewall: with VM 100 down, the desktop has no network
  ([docs/decisions/0012](../decisions/0012-desktop-in-lan.md))

## Running it

```bash
terraform init
terraform plan
```

**Never apply, from the desktop, a change that stops or replaces the
desktop:** the apply ends with the machine it runs on. If the plan shows VM
102 "must be replaced" or a change that reboots it, apply it from another
machine (or from the host).

**Reboot the host before the iGPU goes to another VM** (e.g. a test desktop
next to this one): it cannot be reset, and the next VM's amdgpu crashes on
the state the last one left. Restarting VM 102 itself is fine.

## Building from nothing

1. The host must be ready: `ansible/proxmox-host` (GPU passthrough and data
   disks included).
2. The desktop image's qcow2 on the host: `/var/lib/vz/import/bluefin-bootc-desktop.qcow2`
   ([how to make it](../bootc/README.md)).
3. `terraform apply`.

On first boot blank data disks get a filesystem and the homes are created. An
old home disk that is attached is mounted as it is.

If VM 102 already exists, from another state or made by hand, import it
first:

```bash
terraform import module.desktop.proxmox_virtual_environment_vm.this pve/102
```
