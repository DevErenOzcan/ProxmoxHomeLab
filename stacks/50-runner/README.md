# stacks/50-runner - VM 104

`runner`: the lab's own services, CentOS Stream 10 with a Zot mirror of
`ghcr.io/deverenozcan` and Gatus status checks
([docs/decisions/0016](../../docs/decisions/0016-runner-vm-in-the-lan.md)).
Its OS comes from the [`images/runner`](../../images/runner/README.md) image; this
stack defines only the VM:

- 2 cores, 2 GB RAM, a 20 GB OS disk (`local-lvm`, not backed up)
- in the LAN (`vmbr2`), `10.10.10.20`, outside the DHCP pool: the DMZ reaches
  it on 5000 (the registry) only
- the `runnerdata` data disk (2 GB, backed up: the CA, Gatus's history) and the
  `registry` data disk (60 GB, not backed up: the mirrored images) from
  `config/homelab.yml`
- identity by cloud-init: address, user `admin`, the controllers' SSH keys

## Building from nothing

1. The data disks on the host: `ansible-playbook site.yml --tags storage` in
   `bootstrap/proxmox-host` (it creates `vm-9000-runner-runnerdata` and
   `vm-9000-runner-registry`).
2. The image's qcow2 on the host:
   `/var/lib/vz/import/centos-bootc-runner.qcow2` (the images workflow,
   `qcow2: true`).
3. `terraform init && terraform apply`.
4. The firewall: `ansible-playbook site.yml` in `stacks/15-firewall/opnsense`
   (the `RUNNER` alias, the DMZ's way to the registry, the checks' way to the
   host and the DMZ, the inside DNS name `runner.deverenozcan.com`).
5. The image's [first boot](../../images/runner/README.md#first-boot): the CA
   certificate into `images/common/registry-mirror`, then a new build of the
   DMZ images.
