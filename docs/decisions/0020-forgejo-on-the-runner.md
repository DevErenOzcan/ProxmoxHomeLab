# 0020 - Forgejo on the runner, and nothing else

**Status:** Accepted, 2026-12-25. Supersedes the services of
[0016](0016-runner-vm-in-the-lan.md) and
[0017](0017-runner-on-the-phone-apps-in-the-lan.md) (Zot, Gatus, Caddy); the
phone, its address and its link stay as 0017 has them.

## Context

The lab is applied by hand from the desktop. The runner is to take that over:
a push to GitHub is applied from here, and its runs are followed on a page of
a ready-made tool. That tool may also keep mirrors of the git repositories.
Images are still built by GitHub Actions.

[0015](0015-semaphore-on-the-desktop.md) set Forgejo aside as a whole forge
for one runner. With mirrors wanted too, the forge is part of the job.

## Decision

- **Forgejo is the phone's only service**, a rootful Quadlet unit running as
  an unprivileged user, from the LTS line (15.0) with patch releases by podman
  auto-update.
- **It serves HTTPS itself** on `https://runner.deverenozcan.com`, to the LAN
  only, with a self-signed certificate. No proxy in front of it.
- **Zot, Gatus and Caddy are gone.** What the CI/CD needs next (a Forgejo
  runner, the secrets, the mirrors) is added step by step after this.

## Consequences

- **No registry mirror.** The VMs' images still name it first
  (`images/common/registry-mirror`); the phone refuses the port at once and
  they go on to `ghcr.io`, which both VMs reach. The configuration, and the
  firewall's rule for the DMZ, go when the images are next changed.
- **No status checks** until something replaces Gatus.
- **Nothing runs jobs yet:** Forgejo Actions is on, without a runner.
- **The phone's state is not in a backup:** Forgejo's database and the key
  that encrypts its secrets are on the phone only.
