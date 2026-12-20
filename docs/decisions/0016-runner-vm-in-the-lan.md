# 0016 - A runner VM in the LAN: registry mirror and status checks

**Status:** Superseded by [0017](0017-runner-on-the-phone-apps-in-the-lan.md), 2026-12-20: the services below run on an old phone at the same address, not in a VM.

## Context

The DMZ has no way out ([0013](0013-network-model-2026-12.md)). Its VMs
cannot reach `ghcr.io`, so neither `bootc upgrade` nor podman auto-update
([0003](0003-apps-podman-quadlet.md)) works there: renaming the packages
already needed an image carried over by hand. 0013 listed the ways out: a
temporary egress rule for each update, a registry the DMZ can reach, or a
new VM from a fresh qcow2. The mail server has its own way out on 443
([0014](0014-mail-on-the-home-line.md)); `centos-podman` has none.

Nothing watches the lab either: a stopped service shows up when someone
tries to use it.

A local registry cannot replace `ghcr.io`: the images are built by GitHub
Actions, which cannot reach a registry at home without opening it to the
internet. It can only be a copy that pulls from `ghcr.io`.

Where it runs:

- **On the Proxmox host.** Rejected: the DMZ would get a way to the host.
- **On the desktop**, next to Semaphore ([0015](0015-semaphore-on-the-desktop.md)).
  Rejected: the DMZ would get a way to the one machine that holds the keys to
  the host and the firewall, and a workstation that is rebooted and rebuilt
  more than a server.
- **A segment of its own.** Cleanest, but a new bridge, a new firewall
  interface and a new `config.xml` (the API cannot assign interfaces) for
  one small VM.
- **A VM of its own in the LAN.** Chosen.

## Decision

A VM `runner` (104, `10.10.10.20`, outside the DHCP pool) in the LAN, CentOS
Stream 10 bootc like the others ([images/runner](../../images/runner/README.md),
[stacks/50-runner](../../stacks/50-runner/README.md)), with three Quadlet services:

- **Zot**, a read-only mirror of `ghcr.io/deverenozcan`: anything on request,
  the `centos-bootc-*` OS images ahead of time. No login, nothing can be
  pushed; CI keeps pushing to `ghcr.io`, which stays where images come from.
- **Gatus**, status checks every minute: the host's web UI, the firewall's
  DNS, the desktop's SSH, centos-podman's web ports, the mail ports, the
  registry. Its page is for the LAN only.
- **Caddy**, TLS for both from its own CA. The DMZ images trust that CA for
  this registry only (`/etc/containers/certs.d`), not system-wide.

`centos-podman` and `mail` pull `ghcr.io/deverenozcan/*` through the mirror
first and from `ghcr.io` if it does not answer
([images/common/registry-mirror](../../images/common/registry-mirror/README.md)).

The firewall (feature `runner`, `stacks/15-firewall/opnsense`):

- **DMZ → RUNNER, TCP 5000.** The first and only way from the DMZ into the LAN:
  one host, one port, a service that only serves reads.
- **RUNNER → MGMT_HOST, TCP 8006** and **RUNNER → DMZ, web and mail ports**, for
  the checks. Not SSH: the desktop stays the only controller.
- **RUNNER → the internet** is LAN 40, as for every LAN host.
- `runner.deverenozcan.com` resolves to the VM, inside only.

Semaphore stays on the desktop for now. It can move here later: the VM is
the natural place for it, but it then needs the firewall API and the host's
SSH, which today only the desktop has.

## Consequences

- **The DMZ is no longer closed towards the LAN.** A compromised DMZ VM can
  now talk to Zot. Zot is the whole attack surface there: no login, no
  writes, nothing else listening on that port. The worst a compromised Zot
  could do to the DMZ is serve it bad images; signature checks (cosign, the
  images README) are what close that, and they are still to be turned on.
- **Updates work in the DMZ** without opening it to the internet:
  `bootc upgrade` and `podman auto-update` go to the mirror. A moved tag is
  checked against `ghcr.io` at most once a minute; when `ghcr.io` is down the
  copy is served.
- **The runner VM is a dependency of the DMZ's updates**, not of its running:
  when it is down, the DMZ keeps running what it has, and the mail server
  still reaches `ghcr.io` itself.
- **2 GB of RAM and 82 GB of disk** (20 OS, 2 `runnerdata` backed up, 60
  `registry` not backed up: it can be pulled again).
- **One CA more.** Its root is in git (public) once the VM has made it; a
  lost `runnerdata` disk means a new root in the images.
- **No metrics, no alerts yet.** Prometheus, Grafana and node_exporter are
  left out: most of the VM's RAM for graphs nobody watches yet. They come
  when there is a question only metrics answer (disk filling, memory over
  time); Gatus alerts come when there is a channel to send them to.
