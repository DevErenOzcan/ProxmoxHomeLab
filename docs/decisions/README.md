# Decisions

*Why* this repository is built the way it is. Each file is one decision:
context, decision, consequences. When a decision changes, its file is not
deleted; a new one is written and the old one marked "Superseded by".

| No | Decision | Status |
|---|---|---|
| [0001](0001-bootc-everywhere.md) | Every VM's OS is a bootc image | Accepted |
| [0002](0002-desktop-bluefin.md) | Desktop: Bluefin DX (nvidia-open) | Accepted |
| [0003](0003-apps-podman-quadlet.md) | Apps: CentOS Stream 10 + Podman Quadlet + auto-update | Accepted; where the VM lives superseded by 0017 |
| [0004](0004-independent-data-disks.md) | Data disks are named and independent of VMs | Accepted |
| [0005](0005-backup-layout.md) | Backup layout: data on the Intel, backups on the Samsung | Accepted |
| [0006](0006-no-nas.md) | No NAS; every VM gets its own block disks | Accepted |
| [0007](0007-network-decisions-deferred.md) | Exposure and network decisions deferred | Open |
| [0008](0008-gpu-passthrough-per-function.md) | GPU passthrough function by function | Accepted |
| [0009](0009-firewall-automated-install.md) | The firewall is built from code, from the official image | Accepted |
| [0010](0010-proxmox-version.md) | Proxmox VE: 9.2 now, 9.3 when convenient, no opt-in 7.3 kernel | Accepted |
| [0011](0011-remote-access-wireguard.md) | Remote access: WireGuard on the firewall | Superseded by 0013 (what the VPN reaches) |
| [0012](0012-desktop-in-lan.md) | The desktop lives in the LAN segment | Accepted |
| [0013](0013-network-model-2026-12.md) | Network model 2026-12: MGMT segment, VPN to the desktop only, closed DMZ | Accepted; centos-podman moved to the LAN by 0017 |
| [0014](0014-mail-on-the-home-line.md) | Mail: our own server, straight on the home line | Accepted; mail out through a relay by 0018, public DNS by hand by 0022 |
| [0015](0015-semaphore-on-the-desktop.md) | Semaphore UI on the desktop | Superseded by 0020 |
| [0016](0016-runner-vm-in-the-lan.md) | A runner VM in the LAN: registry mirror and status checks | Superseded by 0017 (where it runs) |
| [0017](0017-runner-on-the-phone-apps-in-the-lan.md) | The runner on an old phone, centos-podman in the LAN | Accepted; its services replaced by 0020 |
| [0018](0018-mail-out-through-a-relay.md) | Mail out through a relay (Brevo): the ISP drops outgoing 25 | Accepted |
| [0019](0019-webmail-in-the-lan.md) | Webmail (Roundcube) on the mail server, from the LAN only | Accepted |
| [0020](0020-forgejo-on-the-runner.md) | Forgejo on the runner, and nothing else | Accepted; its name is now `forgejo.deverenozcan.com` |
| [0021](0021-terraform-or-ansible.md) | Terraform for what has an API, Ansible for the host's and the phone's own OS | Accepted |
| [0022](0022-public-dns-by-hand.md) | Public DNS by hand, in Cloudflare | Accepted |
| [0023](0023-firewall-rules-from-forgejo.md) | The firewall's rules from Forgejo | Accepted |
| [0024](0024-traefik-on-centos-podman.md) | Traefik on centos-podman, one certificate for the lab's names | Not done; only Forgejo's name and the VM's 4 GB stay |
