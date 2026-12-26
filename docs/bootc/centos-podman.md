# centos-podman image (CentOS Stream 10 + Podman Quadlet)

> **Code:** [`bootc/centos-podman/`](../../bootc/centos-podman). Paths and commands below are relative to it.

The operating system of `centos-podman` (VM 110, LAN, `10.10.10.30`), the VM
the apps run on ([docs/decisions/0017](../decisions/0017-runner-on-the-phone-apps-in-the-lan.md)). There
are two layers, changing at different speeds:

| Layer | What | How it arrives |
|---|---|---|
| Platform | this image: CentOS Stream 10 bootc, Podman, Traefik, firewalld, the Quadlet files | git → CI → `bootc upgrade` + reboot (rarely) |
| Apps | each app's own container image | app repo CI → `:prod` tag → `podman auto-update`, **no reboot** |

## Files

| File | What it does |
|---|---|
| `Containerfile` | base image, guest agent, cloud-init, firewalld, zram |
| `files/usr/share/containers/systemd/apps.network` | the network every app shares |
| `files/usr/share/containers/systemd/traefik.container` | the only container publishing ports: 80/443, routing by hostname ([0024](../decisions/0024-traefik-on-centos-podman.md)) |
| `files/etc/traefik/traefik.yml` | its settings, the certificate among them |
| `files/etc/traefik/routes.yml` | which name leads where: the apps, and Forgejo, Proxmox and OPNsense |
| `files/usr/share/containers/systemd/hello.container` | an example app, and the pattern for every real one |
| `files/usr/lib/systemd/system/podman-auto-update.timer.d/` | auto-update **every 3 minutes** instead of daily |
| `files/etc/firewalld/zones/public.xml` | HTTP(S) for everyone, SSH only from the LAN and the controller |
| `files/usr/share/homelab/policy.json` | cosign signatures required for ghcr.io/deverenozcan (once the key is added) |
| `files/etc/containers/registries.d/` | where to look for the signatures in the registry |

The VM's identity (IP, user, SSH key) is not in the image but in Terraform's
cloud-init ([`terraform/stacks/30-centos-podman`](../terraform/30-centos-podman.md)): the same
image can run on more than one VM.

## First boot

Once per VM: three things that are not in git, from the desktop with
`ssh admin@10.10.10.30`.

1. **The Cloudflare token**, for the certificate. In Cloudflare: My Profile >
   API Tokens > Create Token, "Edit zone DNS", the zone `deverenozcan.com` only.
   Traefik does not start without it.

   ```bash
   read -rsp 'Token: ' t; printf %s "$t" | sudo podman secret create --replace cloudflare-dns-token -; unset t
   ```

2. **The right to pull the OS image.** In Forgejo: Settings > Applications, a
   token with `package: read` only; it is the password here.

   ```bash
   sudo podman login --authfile /etc/ostree/auth.json -u eren.ozcan forgejo.deverenozcan.com
   ```

3. **Forgejo's registry instead of the image the VM was made from**, then a
   reboot:

   ```bash
   sudo bootc switch forgejo.deverenozcan.com/eren.ozcan/homelab-centos-podman:latest
   ```

Before Traefik runs there, 2 and 3 have to go straight to the phone, which has
only its own certificate. Until the first reboot:

```bash
echo '10.10.10.20 forgejo.deverenozcan.com' | sudo tee -a /etc/hosts
sudo mkdir -p /etc/containers/certs.d/forgejo.deverenozcan.com
ssh redmi@10.10.10.20 cat /etc/forgejo-ca/forgejo.pem | ssh admin@10.10.10.30 sudo tee /etc/containers/certs.d/forgejo.deverenozcan.com/ca.crt   # from the desktop
```

Afterwards remove both again.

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

a router and a service in `routes.yml`, and the name in the firewall's DNS
([dns.md](../dns.md#names-in-the-lab)). That is a platform change (image,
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
