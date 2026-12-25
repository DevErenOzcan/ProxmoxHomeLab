# 0015 - Semaphore UI on the desktop

**Status:** Superseded by [0020](0020-forgejo-on-the-runner.md), 2026-12-25.

## Context

The playbooks and stacks are run by hand from the desktop's terminal. A web
interface with a run history, and releases started from a button, is
wanted: Semaphore UI, open source, which runs Ansible, Terraform and OpenTofu.
Forgejo's runner was weighed and set aside: it brings a whole forge for one
runner.

Where it runs:

- **On `centos-podman`.** Rejected: [0003](0003-apps-podman-quadlet.md)
  already rejected a runner on the app VM, because whoever can push runs
  code there. Semaphore would be worse: it holds the keys to the host and
  the firewall, next to the apps that are meant for the outside. It would
  also have to leave the DMZ, which reaches nothing ([0013](0013-network-model-2026-12.md)).
- **A VM of its own in the LAN.** Possible, but one more VM on a 24 GB host,
  and new firewall rules, since only the desktop reaches the host and the
  firewall's API.
- **On the desktop.** Chosen.

## Decision

Semaphore UI runs on the desktop (VM 102) as a rootless Podman Quadlet of the
desktop user (`tools/semaphore`, removed since): image
pinned to a version, SQLite in a named volume, listening on
`127.0.0.1:3000` only, started at boot through linger. The admin password
and the key store's encryption key are Podman secrets, never files in git.

## Consequences

- **No network change.** The desktop already is the one machine the firewall
  lets reach the host, the firewall's API and the DMZ (LAN 10, 20, 30).
- **No new trust boundary.** The keys Semaphore uses are the controller's
  own; nothing in the DMZ can reach it.
- **Same limits as the desktop.** It is down when the desktop is, and has no
  network when the firewall is: firewall rebuilds stay on the host.
- **Backups:** its volume lives on `/var/home`, the home data disk, which the
  nightly backup includes.
- **Reached from away only through an SSH tunnel** over the VPN; the VPN
  rules do not change.
- **Terraform state** stays local to the controller's checkout. Semaphore
  clones the repository for each run and so does not see it; Terraform
  templates wait until the state has a place both can reach.
