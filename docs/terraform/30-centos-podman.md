# terraform/stacks/30-centos-podman - VM 110

> **Code:** [`terraform/stacks/30-centos-podman/`](../../terraform/stacks/30-centos-podman). Paths and commands below are relative to it.

`centos-podman`: CentOS Stream 10 running Podman, the VM the apps are
published from. Its OS and the app definitions come from
the [`bootc/centos-podman`](../bootc/centos-podman.md) image; this stack defines
only the VM:

- 2 cores, 2 GB RAM, a 20 GB OS disk (`local-lvm`, not backed up)
- in the LAN (`vmbr2`), `10.10.10.30`, outside the DHCP pool: the apps used
  from home and over the VPN. Nothing that faces the internet runs here
  ([docs/decisions/0017](../decisions/0017-runner-on-the-phone-apps-in-the-lan.md));
  it reaches `ghcr.io` like any LAN host
- identity by cloud-init: address, user `admin`, the controller's SSH key
- data disks: those with `vm: centos-podman` in `terraform/config/homelab.yml` (none yet)

## Running it

From Forgejo ([how](../pipelines.md#terraform-plan-and-apply)): terraform-apply
plans on a push and applies by hand.

## Building from nothing

1. The centos-podman image's qcow2 on the host:
   `/var/lib/vz/import/centos-bootc-podman.qcow2`
   ([how to make it](../bootc/README.md)).
2. terraform-apply for this stack.

## SSH from the desktop

Both are in the LAN segment and the VM's firewalld lets SSH in from
`10.10.10.0/24`: `ssh admin@10.10.10.30`.

## Moved from the DMZ (2026-12-20)

The VM was built in the DMZ (`10.10.20.10`) and moved without being rebuilt:
its state was imported (`terraform import module.centos_podman.proxmox_virtual_environment_vm.this pve/110`)
and the apply changed the bridge, the cloud-init address and the memory,
then the VM was rebooted for cloud-init to take the new address.
