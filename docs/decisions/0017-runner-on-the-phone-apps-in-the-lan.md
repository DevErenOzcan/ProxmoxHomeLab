# 0017 - The runner on an old phone, centos-podman in the LAN

**Status:** Accepted, 2026-12-20; the phone's services replaced by
[0020](0020-forgejo-on-the-runner.md). Supersedes [0016](0016-runner-vm-in-the-lan.md)
(where the runner runs) and [0003](0003-apps-podman-quadlet.md) and
[0013](0013-network-model-2026-12.md) (where `centos-podman` lives).

## Context

The host has 19.4 GiB of RAM and about 3 GB of it was free: the
firewall 2 GB, the desktop 12 GB (no ballooning), `centos-podman` 4 GB. The
runner VM (2 GB, [0016](0016-runner-vm-in-the-lan.md)) and the mail VM (2 GB,
[0014](0014-mail-on-the-home-line.md)) did not fit next to them.

An old phone is free: a Xiaomi Redmi Note 9S (SM7125, 8 ARM64 cores, 5.5 GB
RAM, 128 GB UFS) running Nura, a postmarketOS (Alpine) build with systemd,
Podman 6 and a 6.14 kernel with cgroup v2. It has no KVM
(`CONFIG_VIRTUALIZATION` is off), so it cannot be a Proxmox node or run VMs;
it can run containers. Its only working network is the USB gadget (NCM): its
Wi-Fi firmware is not loaded, and it was plugged into the host's USB port
that went through to the desktop VM.

`centos-podman` sat in a DMZ that had nothing in and nothing out
([0013](0013-network-model-2026-12.md)). Nothing was published from it, so
the DMZ protected it from nobody and only cost it its updates: the runner's
mirror existed for it. The mail server stays in the DMZ: it is the one thing
the internet reaches.

## Decision

- **The runner's three services run on the phone**, not in a VM: Zot, Gatus
  and Caddy as the same Quadlet units, rootful, on the phone's own systemd.
  Its address stays `10.10.10.20` and its name `runner.deverenozcan.com`, so
  the firewall's `RUNNER` rules and the DMZ's mirror settings do not change.
  [`ansible/telephone`](../../ansible/telephone/README.md) is an Ansible
  playbook for the phone; the `runner` image, its VM and its two data disks
  are gone.
- **The phone is a port of the LAN bridge.** It is plugged into the host
  (USB port `1-1.1`, no longer passed to the desktop). Its USB network
  appears on the host as `phone0` (a `.link` file and a udev rule, role
  `phone_link`) and is a port of `vmbr2`, like a VM's NIC. The phone keeps a fixed MAC on that link,
  its old `172.16.42.1` as a second address for recovery, and no DHCP server.
- **`centos-podman` moves to the LAN**: `10.10.10.30`, outside the DHCP pool,
  2 GB of RAM (it runs Caddy and one app). It reaches `ghcr.io` like any LAN
  host and keeps the mirror as its first choice.
- **The DMZ is the mail server's.** Whatever is published to the internet
  later gets a VM of its own there, not `centos-podman`.
- **The mail VM gets 1.5 GB**, not 2: Postfix, Dovecot, rspamd and valkey
  fit, with the image's zram behind them.

## Consequences

- **RAM:** firewall 2 + desktop 12 + centos-podman 2 + mail 1.5 = 17.5 GB of
  19.4, about 1.9 GB left to the host itself, which uses about 1.5. Tight:
  the next VM needs RAM from the desktop (no ballooning) or more RAM. The
  phone adds 5.5 GB that only containers can use.
- **The status checks no longer share the host's fate.** Gatus runs on its
  own power: when the host goes down the phone stays up on its battery and
  still answers (it cannot reach the lab then, which is what it reports).
- **The phone is a single point for the DMZ's updates**, as the VM was; not
  for anything that runs.
- **The LAN is less of a workstation segment**: the desktop, the phone and
  `centos-podman` share it, with no firewall between them. An app compromised
  on `centos-podman` can reach the desktop's SSH (keys only), not Semaphore,
  which listens on the desktop's loopback. Apps that face the internet do not
  go there (above).
- **The phone's state is not in a backup.** The CA's root is in git; its key
  and Gatus's history are on the phone only. A lost phone means a new CA and
  a new commit of its root (bootc/common/registry-mirror).
- **The battery stays at 100 %.** The phone's charger exposes no charge limit;
  a swollen battery is the phone's way of failing. Check it now and then.
- **USB 2.0:** the link is 480 Mbit/s; the mirror serves the DMZ at that
  speed.
- **ARM64 images:** each service on the phone needs an `arm64` build (Zot's
  is a separate image name, `zot-linux-arm64`).
