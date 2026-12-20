# centos-podman image (CentOS Stream 10 + Podman Quadlet)

The operating system of `centos-podman` (VM 110, LAN, `10.10.10.30`), the VM
the apps run on ([docs/decisions/0017](../../docs/decisions/0017-runner-on-the-phone-apps-in-the-lan.md)). There
are two layers, changing at different speeds:

| Layer | What | How it arrives |
|---|---|---|
| Platform | this image: CentOS Stream 10 bootc, Podman, Caddy, firewalld, the Quadlet files | git → CI → `bootc upgrade` + reboot (rarely) |
| Apps | each app's own container image | app repo CI → `:prod` tag → `podman auto-update`, **no reboot** |

## Files

| File | What it does |
|---|---|
| `Containerfile` | base image, guest agent, cloud-init, firewalld, zram |
| `files/usr/share/containers/systemd/apps.network` | the network every app shares |
| `files/usr/share/containers/systemd/caddy.container` | the only container publishing ports: 80/443, routing by hostname |
| `files/etc/caddy/Caddyfile` | the routes |
| `files/usr/share/containers/systemd/hello.container` | an example app, and the pattern for every real one |
| `files/usr/lib/systemd/system/podman-auto-update.timer.d/` | auto-update **every 3 minutes** instead of daily |
| `files/etc/firewalld/zones/public.xml` | HTTP(S) for everyone, SSH only from the LAN and the controller |
| `files/usr/share/homelab/policy.json` | cosign signatures required for ghcr.io/deverenozcan (once the key is added) |
| `files/etc/containers/registries.d/` | where to look for the signatures in the registry |

The VM's identity (IP, user, SSH key) is not in the image but in Terraform's
cloud-init ([`stacks/30-centos-podman`](../../stacks/30-centos-podman/README.md)): the same
image can run on more than one VM.

## Publishing an app

The app lives in its own repository and calls the shared release pipeline:

```yaml
jobs:
  release:
    uses: DevErenOzcan/ProxmoxHomeLab/.github/workflows/app-release.yml@main
    with:
      image: myapp
      test: make test
    secrets: inherit
```

test → build → `ghcr.io/deverenozcan/myapp:<sha>` → cosign signature →
approval in the `production` environment → `:prod`. `:<sha>` never moves;
`:prod` does, and moving it is the deploy.

Once, in this repository, `files/usr/share/containers/systemd/myapp.container`:

```ini
[Container]
Image=ghcr.io/deverenozcan/myapp:prod
Network=apps.network
UserNS=auto
HealthCmd=wget -q -O /dev/null http://127.0.0.1:8080/health
Notify=healthy
AutoUpdate=registry
```

and a site block in the `Caddyfile`. That is a platform change (image,
reboot); every later version is only `:prod` moving.

### How auto-update works

Every 3 minutes `podman-auto-update.timer` compares, for each unit with
`AutoUpdate=registry`, the digest of the tag in the registry with that of the
running container. If they differ it pulls the new image and restarts the
unit. If the unit does not come up healthy (`Notify=healthy`), it goes back to
the old image.

```bash
podman auto-update --dry-run
journalctl -u podman-auto-update
```

### Rolling back

The `app-rollback` workflow points `:prod` back at an earlier `:<sha>`; the
VM follows within 3 minutes.

### Persistent data

An app's data lives on a data disk of its own:

1. `config/homelab.yml` → `data_disks`: `{ vm: centos-podman, name: myapp, size_gb: 10, backup: true }`
2. On the host `ansible-playbook site.yml --tags storage`, then `terraform
   apply` in `stacks/30-centos-podman` (the disk is attached).
3. In the image, a `var-mnt-myapp.mount` (like the desktop's
   `var-mnt-postgres.mount`), enabled with `systemctl enable`.
4. In the Quadlet, `RequiresMountsFor=/var/mnt/myapp` and
   `Volume=/var/mnt/myapp:/data:Z`.

## Private registry

If the ghcr packages are private, the VM needs read access: a token with
`read:packages` only, in `/etc/containers/auth.json`. It stays out of git;
for now it is put there by hand:

```bash
sudo podman login ghcr.io --authfile /etc/containers/auth.json
```

## Signatures

`policy.json` requires a cosign signature for every image under
`ghcr.io/deverenozcan`, but only takes effect once the public key is in the
image (without it every pull would fail). To turn it on:

```bash
cosign generate-key-pair
```

`cosign.key` and its password become the GitHub secrets `COSIGN_PRIVATE_KEY`
/ `COSIGN_PASSWORD` (here and in the app repositories); `cosign.pub` is
committed as `files/etc/pki/containers/homelab-cosign.pub`. From the next
image on, an unsigned image does not run on the VM. **Order matters:** signed
images first, then the key; otherwise the existing unsigned `:prod` tags can
no longer be pulled.

## Package renamed (2026-12-17)

The image used to be published as `ghcr.io/deverenozcan/homelab-centos-podman`,
and for a few hours on 2026-12-17 as `centos-bootc-podman-server`; it is now
`ghcr.io/deverenozcan/centos-bootc-podman`. A VM made before the rename keeps
following the old name, which no longer gets builds: once the first
`centos-bootc-podman` build is on ghcr.io, move it over once, then reboot.

```bash
sudo bootc switch ghcr.io/deverenozcan/centos-bootc-podman:latest
```
