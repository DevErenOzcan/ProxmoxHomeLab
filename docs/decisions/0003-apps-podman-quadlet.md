# 0003 - Apps: CentOS Stream 10 + Podman Quadlet + auto-update

**Status:** Accepted, 2026-12-04. Where the VM lives: superseded by
[0017](0017-runner-on-the-phone-apps-in-the-lan.md) (the LAN, 2 GB).

## Context

The apps need a machine to be published from. The host is a single 24 GB
laptop. Kubernetes is well known here, but high availability is meaningless on
one host, and the control plane (and Argo CD) would take a good share of the
RAM.

## Decision

- **The `centos-podman` VM:** CentOS Stream 10 bootc, 2 vCPU, 4 GB RAM, in the DMZ.
- **Apps:** Podman Quadlet units inside the image
  (`/usr/share/containers/systemd`). systemd supervises them.
- **Deploy:** the app repositories' CI produces `:<sha>` and, after approval,
  moves `:prod` to it. On the VM `podman-auto-update` checks `:prod` every 3
  minutes, pulls and restarts when it moved, and goes back if the new version
  does not come up healthy.
- **Caddy in front:** the only container publishing ports.
- **Development with Compose on the desktop** (fast, one file); publishing
  with Quadlet on `centos-podman`.

Considered and not chosen:

- **Kubernetes (k3s) + Argo CD:** ~1.5 GB more RAM on one node, and one more
  layer to maintain. To be revisited when the number of apps, or a second
  physical machine, calls for it.
- **A self-hosted GitHub runner on the VM:** lets GitHub workflows run
  privileged commands on the VM; anyone who can push runs code there.
- **A pull agent of our own:** auto-update already does the same job.

## Consequences

- The platform (image) changes rarely and with a reboot; the apps without one.
- Which version runs is recorded in the registry tag, not in git; the
  `:<sha>` tags and the CI history keep it traceable.
- Signing: cosign; the VM's policy rejects unsigned images once the public key
  is added.
