# images - the VMs' operating systems

| Directory | Package on ghcr.io/deverenozcan |
|---|---|
| `desktop` | `bluefin-bootc-desktop` |
| `centos-podman` | `centos-bootc-podman` |
| `mail` | `centos-bootc-mail` |

The runner phone builds them
([build-images.yml](../.forgejo/workflows/build-images.yml),
[docs/decisions/0020](../docs/decisions/0020-forgejo-on-the-runner.md)): the
ones a push to `main` touches, and all of them on Mondays without the cache,
for the base images' updates. Two settings of the repository in Forgejo,
under "Actions", decide how far an image goes:

| Setting | Without it | With it |
|---|---|---|
| secret `GHCR_TOKEN`: a GitHub token (classic) with `write:packages` | the image stays on the phone | pushed as `:<short sha>` |
| variable `IMAGES_LATEST` = `true` | `:latest` stays where it is, no VM changes | `:latest` moves too, and the VMs follow |

## By hand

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
