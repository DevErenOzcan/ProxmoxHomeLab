# 0020 - Forgejo on the runner, and nothing else

**Status:** Accepted, 2026-12-25. Supersedes the services of
[0016](0016-runner-vm-in-the-lan.md) and
[0017](0017-runner-on-the-phone-apps-in-the-lan.md) (Zot, Gatus, Caddy); the
phone, its address and its link stay as 0017 has them.

## Context

The lab is applied by hand from the desktop. The runner is to take that over:
a push is applied from here, and its runs are followed on a page of a
ready-made tool. A firewall rule pushed to the repository is to be live within
a minute, which rules out waiting for GitHub's runners or polling GitHub.

[0015](0015-semaphore-on-the-desktop.md) set Forgejo aside as a whole forge
for one runner. With the repositories moving home too, the forge is the job.
Semaphore would do for the runs alone; GitLab, which also keeps Terraform
states, wants 8 GB of RAM.

## Decision

- **Forgejo is the repository's home.** Pushes, issues and pull requests go
  there; it pushes every branch and tag on to GitHub, which is a copy to read
  and to start again from. What is pushed to GitHub directly is overwritten.
- **Forgejo and its runner are the phone's only services.** Forgejo is a rootful Quadlet unit running as
  an unprivileged user, from the LTS line (15.0) with patch releases by podman
  auto-update.
- **It serves HTTPS itself** on `https://runner.deverenozcan.com`, to the LAN
  only, with a self-signed certificate. No proxy in front of it.
- **Jobs run inside the runner's own container**, which carries Terraform,
  Ansible and shellcheck: the phone's kernel has no Podman networks for a
  container per job, and a job starts without pulling anything. It has no
  capabilities, no Podman socket and none of Forgejo's files.
- **`.forgejo/workflows/check.yml` is the first pipeline**, on every push: what
  GitHub's `validate` did, without secrets. Plans and applies come next, and
  need a place for the Terraform states.
- **The OS images stay with GitHub Actions** (`.github/workflows`) until there
  is a runner for amd64: the phone is ARM64.
- **Zot, Gatus and Caddy are gone.**

## Consequences

- **No registry mirror.** The VMs' images still name it first
  (`images/common/registry-mirror`); the phone refuses the port at once and
  they go on to `ghcr.io`, which both VMs reach. The configuration, and the
  firewall's rule for the DMZ, go when the images are next changed.
- **No status checks** until something replaces Gatus.
- **Jobs share one container.** Whoever can push to a repository here can read
  what another job left in it, so Forgejo is for the owner's repositories.
- **The phone's state is not in a backup:** Forgejo's database (issues, pull
  requests, secrets) and the key that encrypts it are on the phone only. The
  code is on GitHub and on the desktop too.
