# images - the VMs' operating systems

| Directory | Package on ghcr.io/deverenozcan |
|---|---|
| `desktop` | `bluefin-bootc-desktop` |
| `centos-podman` | `centos-bootc-podman` |
| `mail` | `centos-bootc-mail` |

**Nothing builds them automatically now** (2026-12-25,
[docs/decisions/0020](../docs/decisions/0020-forgejo-on-the-runner.md)): GitHub
Actions is gone and the runner phone is ARM64, the VMs are not. Until there is
an amd64 runner, a change here, and the base images' updates, reach a VM only
after a build by hand. The commands are the ones the workflow ran.

On an amd64 Linux machine with room (the desktop image unpacks to well over
10 GB), from the repository's root, for example for `mail`:

```bash
image=ghcr.io/deverenozcan/centos-bootc-mail
tag=$(git rev-parse --short=7 HEAD)
sudo podman build -f images/mail/Containerfile -t "$image:$tag" -t "$image:latest" images
sudo podman login ghcr.io
sudo podman push "$image:$tag"
sudo podman push "$image:latest"
```

`centos-podman` and `mail` look for a new `:latest` by themselves, install it
and **reboot** (`bootc-fetch-apply-updates.timer`); the desktop waits for
`sudo bootc upgrade`.

## A disk for a new VM

The image as a bootable qcow2, for the host's `/var/lib/vz/import/`:

```bash
mkdir -p output
sudo podman run --rm --privileged --security-opt label=type:unconfined_t \
  -v ./config.toml:/config.toml:ro -v ./output:/output \
  -v /var/lib/containers/storage:/var/lib/containers/storage \
  quay.io/centos-bootc/bootc-image-builder:latest \
  --type qcow2 --rootfs ext4 "$image:$tag"
```

`config.toml` is empty for `centos-podman` and `mail`: cloud-init makes their
user. For `desktop` it holds the user `ubuntu` (never commit the password's
hash, from `openssl passwd -6`):

```toml
[[customizations.user]]
name = "ubuntu"
password = "<hash>"
key = "<the controller's public key>"
groups = ["wheel"]
```
