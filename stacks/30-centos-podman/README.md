# stacks/30-centos-podman - VM 110

`centos-podman`: CentOS Stream 10 running Podman, the VM the apps are
published from. Its OS and the app definitions come from
the [`images/centos-podman`](../../images/centos-podman/README.md) image; this stack defines
only the VM:

- 2 cores, 4 GB RAM, a 20 GB OS disk (`local-lvm`, not backed up)
- in the DMZ (`vmbr3`), `10.10.20.10`: everything meant for the outside runs
  here, and even when compromised it reaches neither the LAN, nor the home
  network, nor its DMZ neighbours
- identity by cloud-init: address, user `admin`, the controller's SSH key
- data disks: those with `vm: centos-podman` in `config/homelab.yml` (none yet)

## Running it

```bash
terraform init
terraform plan
```

## Building from nothing

1. The centos-podman image's qcow2 on the host:
   `/var/lib/vz/import/centos-bootc-podman-server.qcow2`
   (the images workflow, `qcow2: true`).
2. `terraform apply`.

## SSH from the desktop

The desktop is in the LAN segment, which may reach the DMZ, and the VM's
firewalld lets SSH in from `10.10.10.0/24`
([docs/decisions/0012](../../docs/decisions/0012-desktop-in-lan.md)).
