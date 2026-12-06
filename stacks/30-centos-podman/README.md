# stacks/30-centos-podman - VM 110

`centos-podman`: CentOS Stream 10 running Podman, the VM the apps are
published from. Its OS and the app definitions come from
the [`images/centos-podman`](../../images/centos-podman/README.md) image; this stack defines
only the VM:

- 2 cores, 4 GB RAM, a 20 GB OS disk (`local-lvm`, not backed up)
- in the DMZ (`vmbr2`), `10.10.20.10`: everything meant for the outside runs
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
   `/var/lib/vz/import/homelab-centos-podman.qcow2`
   (the images workflow, `qcow2: true`).
2. `terraform apply`.

## Known gap

The desktop is on the home network, centos-podman in the DMZ; today the
firewall blocks the home network from entering the DMZ. SSH from the desktop
to centos-podman needs a firewall rule, to be settled with the network
decisions
([docs/decisions](../../docs/decisions)).
