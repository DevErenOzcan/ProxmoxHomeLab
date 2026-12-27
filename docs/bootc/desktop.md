# Desktop image (Bluefin DX + NVIDIA)

> **Code:** [`bootc/desktop/`](../../bootc/desktop). Paths and commands below are relative to it.

The operating system of the desktop VM (102), a bootc image defined in git.
The base is Universal Blue's `bluefin-dx-nvidia-open:stable`: GNOME, developer
tools (Docker, Podman, VS Code) and the signed open NVIDIA module. This
directory adds only what is specific to this machine; `../common` holds what
every image shares. `/usr` is read-only: a system change that is not in the
image is gone with the next image.

| File | What it does |
|---|---|
| `Containerfile` | base image, `qemu-guest-agent`, enabling units, `bootc container lint` |
| `../common/files/usr/libexec/data-disk-mkfs` | gives a blank data disk ext4, once; never touches a disk with anything on it |
| `../common/files/usr/libexec/home-init` | creates the users' homes on a blank home disk, labels it for SELinux |
| `../common/files/etc/systemd/zram-generator.conf` | zram swap, half of RAM, zstd |
| `../common/files/usr/lib/sysctl.d/90-zram.conf` | memory settings suited to zram |
| `../common/files/usr/lib/tmpfiles.d/mglru.conf` | MGLRU `min_ttl_ms=1000`: OOM instead of freezing |
| `files/usr/lib/systemd/system/var-home.mount` | data disk `home` → `/var/home` |
| `files/usr/lib/systemd/system/var-mnt-postgres.mount` | data disk `postgres` → `/var/mnt/postgres` |
| `files/usr/share/containers/systemd/postgres.container` | the read-only reference database (Quadlet) |
| `files/etc/dconf/db/local.d/00-homelab` | GNOME defaults (Turkish keyboard, dark theme, RDP, ...) |
| `files/etc/NetworkManager/system-connections/lan.nmconnection` | static IP in the LAN segment bound to VM 102's MAC: `10.10.10.11` |
| `files/usr/share/flatpak/preinstall.d/homelab.preinstall` | Brave, Extension Manager, Steam, Deskflow from Flathub, installed at boot |
| `files/usr/share/homelab/distrobox/` | the `ubuntu-claude` box: its definition and the apt key for Claude Desktop |
| `files/etc/tuned/` | power profile Performance (`throughput-performance`) by default |

## Disks

| Disk | Where | What | Backed up |
|---|---|---|---|
| OS (`local-lvm`) | `/`, `/var` | the system, Docker's own data (`/var/lib/docker`) | no: rebuilt from the image |
| `home` (`vmdata`) | `/var/home` (= `/home`) | settings, projects, the repo checkout, Terraform state, `~/data/init.sql.gz` | yes |
| `postgres` (`vmdata`) | `/var/mnt/postgres` | the loaded reference database | no: reloaded from the dump |

The disks reach the VM named by their serial
(`/dev/disk/by-serial/<name>`, from
`../common/files/usr/lib/udev/rules.d/61-data-disk-by-serial.rules`). A blank one gets ext4 on
first boot; one with something on it is mounted as it is.

Docker volumes live under `/var/lib/docker`, on the OS disk, and are not
backed up. Container data worth keeping goes into the home via a bind mount
(`~/containers/<app>`) or onto a data disk of its own.

## Apps and the power profile

What was installed by hand once is in the image now, so a rebuilt VM comes
back with it:

- **Flatpaks:** Brave, Extension Manager, Steam and Deskflow, listed in
  [`files/usr/share/flatpak/preinstall.d/homelab.preinstall`](../../bootc/desktop/files/usr/share/flatpak/preinstall.d/homelab.preinstall).
  Bluefin's `flatpak-preinstall.service` installs what is listed and missing
  at boot. A new app: add it there instead of only installing it.
- **The `ubuntu-claude` box:** Ubuntu 24.04 with Claude Desktop and adb,
  fastboot, git, python and the network tools. The box lives in the home
  disk's container storage and survives on its own; to make it again:

  ```bash
  distrobox assemble create --file /usr/share/homelab/distrobox/ubuntu-claude.ini
  ```

  Its definition and the apt key of Anthropic's repository are in
  [`files/usr/share/homelab/distrobox/`](../../bootc/desktop/files/usr/share/homelab/distrobox).
- **Power profile:** Performance (`throughput-performance` through
  tuned-ppd), in [`files/etc/tuned/`](../../bootc/desktop/files/etc/tuned). A machine that already
  has its own `/etc/tuned` keeps it; the image only sets the default.

## The reference database

`postgres.container` (Quadlet, rootful Podman): PostgreSQL 17, on
`127.0.0.1:5432` only, every transaction read-only
(`default_transaction_read_only=on`). On first start with an empty data
directory it loads the `*.sql.gz` files in `~/data` (6 GB, may take over an
hour), and never reads them again. On a blank system (no dump in `~/data`
and an empty disk) it is skipped; copy the dump in and
`sudo systemctl start postgres`.

```bash
systemctl status postgres
journalctl -u postgres -f
psql -h 127.0.0.1 -U postgres
```

To load it again:

```bash
sudo systemctl stop postgres
sudo rm -rf /var/mnt/postgres/data
sudo systemctl start postgres
```

## Updating

1. Change `bootc/desktop/` or `bootc/common/` and push to `main`.
2. The runner phone builds the image (`bootc-build`) and pushes it to
   Forgejo's registry as `homelab-desktop:<short sha>`.
3. `bootc-deploy`, by hand, with image `desktop`: moves `:latest` to it and
   tells the VM over SSH to stage it (`/usr/libexec/homelab-update`). The VM
   restarts into it at the next reboot, or at once with the input `reboot`.

The runner's key (secret `DESKTOP_SSH_KEY`, public half in
`etc/ssh/homelab-authorized-keys/ubuntu`) is accepted from the phone only and
may run nothing but that script, as root (`etc/sudoers.d/50-homelab-update`).
The registry login travels with the call and is kept in `/run` only while the
script runs; Forgejo's certificate is in the image
(`etc/containers/certs.d/forgejo.deverenozcan.com/ca.crt`).

Moving a VM from ghcr.io to Forgejo has to be done once by hand, because the
old image has neither the key nor the certificate:

```bash
sudo mkdir -p /etc/containers/certs.d/forgejo.deverenozcan.com
sudo cp ~/forgejo-ca.crt /etc/containers/certs.d/forgejo.deverenozcan.com/ca.crt
sudo podman login forgejo.deverenozcan.com -u eren.ozcan --authfile /run/ostree/auth.json
sudo bootc switch forgejo.deverenozcan.com/eren.ozcan/homelab-desktop:latest
sudo systemctl reboot
```

`/boot` (1 GB) holds two kernels only: if a switch fails for its space, drop
the oldest deployment first with `sudo rpm-ostree cleanup -r`.

Bluefin's own updates come the same way: all images are built weekly.

## Rolling back

```bash
sudo bootc rollback
```

```bash
sudo bootc switch forgejo.deverenozcan.com/eren.ozcan/homelab-desktop:<sha>
```

`rollback` returns to the previous image; `switch` moves to the image of any
commit in git history. The previous image can also be picked from the boot
menu.

## Building from nothing

Make a bootable qcow2 from the image ([the images' page](README.md)). User
`ubuntu` (UID 1000) comes with the controller's SSH key and the password hash
given there, which is not in the repository.

Put the qcow2 on the host as `/var/lib/vz/import/bluefin-bootc-desktop.qcow2`, then
[`terraform/stacks/20-desktop`](../terraform/20-desktop.md).

Secure Boot is off in the VM (Terraform), so Universal Blue's signing key
need not be enrolled.

## Package renamed (2026-12-17)

The image used to be published as `ghcr.io/deverenozcan/homelab-desktop`. A VM made
before the rename keeps following the old name, which no longer gets
builds: once the first `bluefin-bootc-desktop` build is on ghcr.io, move it over once,
then reboot.

```bash
sudo bootc switch ghcr.io/deverenozcan/bluefin-bootc-desktop:latest
```
