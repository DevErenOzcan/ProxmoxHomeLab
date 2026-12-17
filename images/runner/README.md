# runner image (CentOS Stream 10 + Zot, Gatus, Caddy)

The operating system of `runner` (VM 104, LAN, `10.10.10.20`): the lab's own
services ([docs/decisions/0016](../../docs/decisions/0016-runner-vm-in-the-lan.md)).

| Port | What | Who |
|---|---|---|
| 5000 | the registry mirror, HTTPS, read-only, no login | the LAN and the DMZ |
| 443 | the status page (Gatus), `https://runner.deverenozcan.com` | the LAN |
| 22 | SSH | the LAN |

Zot and Gatus listen on `127.0.0.1` only; Caddy, on the host network, is the
one thing that faces the network, so firewalld's zone sees every port.

## The registry mirror

A copy of `ghcr.io/deverenozcan`, for the DMZ, which cannot reach ghcr.io
([0013](../../docs/decisions/0013-network-model-2026-12.md)). Nothing is
pushed to it: CI keeps pushing to ghcr.io, and Zot fetches from there
(`files/etc/zot/config.json`):

- **On request**, any `deverenozcan/*` image. A tag already here is checked
  against ghcr.io at most once a minute, so a moved `:prod` or `:latest`
  reaches `podman auto-update` and `bootc upgrade`. If ghcr.io does not answer
  within 10 seconds, the copy here is served.
- **Every 6 hours**, ahead of time, `:latest` and `:prod` of the
  `centos-bootc-*` OS images, so an upgrade does not wait for the download.
- **Kept:** `latest`, `prod` and the 5 newest tags of each image; the rest,
  and anything untagged, is collected after a day. The desktop's image is
  served only if something asks for it; the desktop itself pulls from
  ghcr.io.

The VMs that use it carry [`common/registry-mirror`](../common/registry-mirror/README.md):
mirror first, ghcr.io if the mirror does not answer.

## The status page

Gatus checks, every minute (`files/etc/gatus/config.yaml`): the Proxmox web
UI, the firewall's DNS, the desktop's SSH, centos-podman's 80 and 443, the
mail ports 25, 465, 587, 993, and the registry. History in SQLite on the
`runnerdata` disk. No alerts yet: Gatus can send them (e-mail, Telegram, ...)
once there is somewhere to send to.

Not here, on purpose: Prometheus, Grafana and node_exporter. A metrics stack
would be most of this VM's RAM for graphs nobody watches yet; 0016 says
when to add it.

## The CA

Caddy's `local_certs`: its own CA, made on first start, in
`/var/mnt/runnerdata/caddy/data/caddy/pki/authorities/local/`. The root is valid
for 10 years; Caddy renews the server certificate by itself. The DMZ images
trust the root for the registry only (`/etc/containers/certs.d`), not
system-wide. The `runnerdata` disk is backed up, so a rebuilt VM keeps the same
CA.

## What is where

| What | Where | From |
|---|---|---|
| Zot, Gatus, Caddy settings and units | the image (`files/`) | git |
| the CA and certificates | `/var/mnt/runnerdata/caddy/` | data disk, Caddy |
| check history | `/var/mnt/runnerdata/gatus/` | data disk, Gatus |
| mirrored images | `/var/mnt/registry/zot/` | data disk, Zot from ghcr.io |

| File | What it does |
|---|---|
| `Containerfile` | packages, units |
| `files/usr/share/containers/systemd/{zot,gatus,caddy}.container` | the three services |
| `files/etc/zot/config.json` | what is mirrored, how long it is kept |
| `files/etc/gatus/config.yaml` | the checks |
| `files/etc/caddy/Caddyfile` | TLS on 5000 and 443 |
| `files/etc/firewalld/zones/public.xml` | 5000 for the LAN and DMZ, 443 and SSH for the LAN |
| `files/usr/lib/systemd/system/var-mnt-*.mount` | the two data disks |

## First boot

After `terraform apply` in [`stacks/50-runner`](../../stacks/50-runner/README.md)
and the firewall, from the desktop:

```bash
ssh admin@10.10.10.20 systemctl --failed     # nothing
curl -k https://runner.deverenozcan.com:5000/v2/ # {}

# The CA, for the DMZ images (common/registry-mirror/README.md)
ssh admin@10.10.10.20 sudo cat /var/mnt/runnerdata/caddy/data/caddy/pki/authorities/local/root.crt \
  > "images/common/registry-mirror/etc/containers/certs.d/runner.deverenozcan.com:5000/ca.crt"
```

Commit the certificate; once the images workflow has built, on centos-podman
and mail: `sudo bootc upgrade && sudo systemctl reboot`. The upgrade itself
still comes from ghcr.io the old way (the mail server reaches it; centos-podman
needs the image carried over by hand once). After it, they pull through the
mirror:

```bash
ssh admin@10.10.20.10 sudo podman pull ghcr.io/deverenozcan/centos-bootc-podman-server:latest
ssh admin@10.10.10.20 sudo journalctl -u zot | grep -i sync   # the pull, synced from ghcr.io
```
