# centos-podman image (CentOS Stream 10 + Podman Quadlet)

> **Code:** [`bootc/centos-podman/`](../../bootc/centos-podman). Paths and commands below are relative to it.

The operating system of `centos-podman` (VM 110, LAN, `10.10.10.30`), the VM
the apps run on ([docs/decisions/0017](../decisions/0017-runner-on-the-phone-apps-in-the-lan.md)). There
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
| `files/usr/share/containers/systemd/{prometheus,pve-exporter,grafana}.container` | monitoring, see [Monitoring](#monitoring) |
| `files/etc/prometheus/prometheus.yml` | what Prometheus reads |
| `files/etc/grafana/` | Grafana's data source and dashboards |
| `files/usr/lib/systemd/system/podman-auto-update.timer.d/` | auto-update **every 3 minutes** instead of daily |
| `files/etc/firewalld/zones/public.xml` | HTTP(S) for everyone, SSH only from the LAN and the controller |
| `files/usr/share/homelab/policy.json` | cosign signatures required for ghcr.io/deverenozcan (once the key is added) |
| `files/etc/containers/registries.d/` | where to look for the signatures in the registry |

The VM's identity (IP, user, SSH key) is not in the image but in Terraform's
cloud-init ([`terraform/stacks/30-centos-podman`](../terraform/30-centos-podman.md)): the same
image can run on more than one VM.

## Publishing an app

The app lives in its own repository, which builds
`ghcr.io/deverenozcan/myapp:<sha>` and moves `:prod` to it. `:<sha>` never
moves; `:prod` does, and moving it is the deploy. The pipeline that did this
for every app was GitHub Actions and is gone
([0020](../decisions/0020-forgejo-on-the-runner.md)); its Forgejo
successor is not written yet.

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

Point `:prod` back at an earlier `:<sha>` (`skopeo copy`); the VM follows
within 3 minutes.

### Persistent data

An app's data lives on a data disk of its own:

1. `terraform/config/homelab.yml` → `data_disks`: `{ vm: centos-podman, name: myapp, size_gb: 10, backup: true }`
2. `terraform apply` in `terraform/stacks/05-storage`, then `terraform
   apply` in `terraform/stacks/30-centos-podman` (the disk is attached).
3. In the image, a `var-mnt-myapp.mount` (like the desktop's
   `var-mnt-postgres.mount`), enabled with `systemctl enable`.
4. In the Quadlet, `RequiresMountsFor=/var/mnt/myapp` and
   `Volume=/var/mnt/myapp:/data:Z`.

## Monitoring

Prometheus reads the Proxmox host and its guests through pve-exporter, and the
phone's node-exporter (`ansible/telephone`, `--tags metrics`), every 30 s, and
keeps 30 days in a volume on the OS disk: rebuilt VM, empty history, nothing
else lost. Grafana shows it at https://grafana.deverenozcan.com, from the LAN
only (Caddy, `tls internal`; the name is an Unbound override in
`16-firewall-rules`). Anyone in the LAN may look; editing needs the admin
login. The dashboards are files in `files/etc/grafana/dashboards/`: a change
made in the UI is lost unless it is saved into the file.

Two Podman secrets, put by hand once, never in the image:

| Secret | What | Made with |
|---|---|---|
| `pve-exporter` | pve-exporter's `pve.yml`: token `monitoring@pve!exporter` (role PVEAuditor on `/`, read only) | `sudo podman secret create pve-exporter pve.yml` |
| `grafana-admin` | Grafana's admin password, also in the controller's `.env` (`GRAFANA_ADMIN_PASSWORD`) | `printf '%s' '<password>' \| sudo podman secret create grafana-admin -` |

The Proxmox user and token, on the host:

```bash
pveum user add monitoring@pve
pveum acl modify / --users monitoring@pve --roles PVEAuditor
pveum user token add monitoring@pve exporter --privsep 0
```

pve-exporter reaches the API (10.10.1.2:8006) through OPNsense rule
`lan_podman_host`. Proxmox measures a VM's memory from the host, so a guest
whose page cache has filled its RAM shows as full.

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

`cosign.key` and its password go to whatever builds the images, never into git;
`cosign.pub` is committed as `files/etc/pki/containers/homelab-cosign.pub`. From the next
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
