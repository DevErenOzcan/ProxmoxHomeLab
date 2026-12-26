# bootc - the VMs' operating systems

> **Code:** [`bootc/`](../../bootc). The commands below run from the repository's root.

| Directory | Image in Forgejo's registry | Running VMs still follow (ghcr.io) |
|---|---|---|
| [`desktop`](desktop.md) | `forgejo.deverenozcan.com/eren.ozcan/homelab-desktop` | `ghcr.io/deverenozcan/bluefin-bootc-desktop` |
| [`centos-podman`](centos-podman.md) | `forgejo.deverenozcan.com/eren.ozcan/homelab-centos-podman` | moved |
| [`mail`](mail.md) | `forgejo.deverenozcan.com/eren.ozcan/homelab-mail` | `ghcr.io/deverenozcan/centos-bootc-mail` |
| `common` | files every image shares | |

The runner phone builds them and pushes them to Forgejo's own registry
([pipelines](../pipelines.md#os-images-bootc-build-and-bootc-deploy),
[0020](../decisions/0020-forgejo-on-the-runner.md)):

```mermaid
flowchart LR
  push["push to main<br/>under bootc/"] --> build["bootc-build<br/>build-agent"]
  cron["Mondays<br/>without the cache"] --> build
  build -->|":short sha"| reg[("Forgejo registry")]
  deploy["bootc-deploy<br/>by hand"] -->|"moves :latest"| reg
  reg -->|"bootc upgrade"| vm["VMs"]
```

`centos-podman` is moved to Forgejo's registry with Traefik
([how](centos-podman.md#first-boot)). `mail` and `desktop` still follow their old
ghcr.io names, which no longer get builds: until each is moved with `bootc
switch`, `bootc-deploy` changes nothing on them.

## By hand

On an amd64 Linux machine with room (the desktop image unpacks to well over
10 GB), from the repository's root, for example for `mail`:

```bash
image=ghcr.io/deverenozcan/centos-bootc-mail
tag=$(git rev-parse --short=7 HEAD)
sudo podman build -f bootc/mail/Containerfile -t "$image:$tag" -t "$image:latest" bootc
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
