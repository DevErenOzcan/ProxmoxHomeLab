# tools/semaphore - Semaphore UI on the desktop

Semaphore UI, a web interface for running the repository's Ansible playbooks
and Terraform stacks, with a history of every run. It runs on the desktop
(VM 102, the controller) as a rootless Podman Quadlet of the desktop user;
why there and not on `centos-podman` is
[docs/decisions/0015](../../docs/decisions/0015-semaphore-on-the-desktop.md).

| | |
|---|---|
| Address | `http://127.0.0.1:3000`, on the desktop only |
| Image | `docker.io/semaphoreui/semaphore:v2.20.26` (pinned in `quadlet/semaphore.container`) |
| Database | SQLite in the `semaphore-data` volume (on `/var/home`, so in the nightly backup) |
| Admin | user `admin`; password in `~/.config/semaphore/admin-parola.txt` (mode 600, never in git) |
| Unit | `semaphore.service` (user), started at boot through linger |

## Installing

On the desktop, as the desktop user, from the repository's root:

```bash
umask 077; mkdir -p ~/.config/semaphore ~/.config/containers/systemd
head -c 24 /dev/urandom | base64 | tr -d '/+=' | head -c 28 > ~/.config/semaphore/admin-parola.txt
podman secret create semaphore-admin-password ~/.config/semaphore/admin-parola.txt
head -c 32 /dev/urandom | base64 | tr -d '\n' | podman secret create semaphore-access-key-encryption -
head -c 32 /dev/urandom | base64 | tr -d '\n' | podman secret create semaphore-cookie-hash -
head -c 32 /dev/urandom | base64 | tr -d '\n' | podman secret create semaphore-cookie-encryption -
cp tools/semaphore/requirements.txt ~/.config/semaphore/
cp tools/semaphore/quadlet/* ~/.config/containers/systemd/
systemctl --user daemon-reload
systemctl --user start semaphore.service
loginctl enable-linger "$USER"
```

`semaphore-access-key-encryption` encrypts Semaphore's key store. Losing it
makes the stored keys unreadable; it lives only in Podman's secret store
(`~/.local/share/containers/storage/secrets`, on the backed-up home disk).
The two `semaphore-cookie-*` secrets sign and encrypt the login cookie, so
sessions survive a restart. A second installation (another machine) gets
its own secrets, never a copy.

From away, through the VPN (which reaches the desktop's SSH only):

```bash
ssh -L 3000:127.0.0.1:3000 <user>@10.10.10.11
```

## Operating

```bash
systemctl --user status semaphore.service
systemctl --user restart semaphore.service
journalctl --user -u semaphore.service
podman healthcheck run semaphore
```

Upgrading: change the tag in `quadlet/semaphore.container`, copy it again,
`systemctl --user daemon-reload && systemctl --user restart semaphore.service`.

Removing (the database and the key store go with the volume):

```bash
systemctl --user stop semaphore.service
rm ~/.config/containers/systemd/semaphore.container ~/.config/containers/systemd/semaphore-data.volume
systemctl --user daemon-reload
podman volume rm semaphore-data
podman secret rm semaphore-admin-password semaphore-access-key-encryption semaphore-cookie-hash semaphore-cookie-encryption
rm -r ~/.config/semaphore
```

Python packages the playbooks need beyond the image's (`httpx` for the
firewall's modules) are in `requirements.txt`; the container pip-installs
them at every start. After changing it: copy it again and restart.

## The firewall's templates

The `opnsense_config` role reads the WireGuard server's key pair from
`stacks/15-firewall/.generated/wireguard-server.json`, which is not in git, so
Semaphore's clone of the repository lacks it. The Quadlet mounts that one
file read-only at `/etc/semaphore/secrets/wireguard-server.json`, and the
firewall templates pass `-e opnsense_wg_keyfile=` with that path, plus
`-e opnsense_host=10.10.10.1` (the desktop reaches the firewall's API on the
LAN gateway only). The file stays mode 600; the container's user (uid 1001,
host uid = first subuid + 1000) gets read access through an ACL:

```bash
sub=$(awk -F: -v u="$USER" '$1 == u { print $2; exit }' /etc/subuid)
setfacl -m "u:$((sub + 1000)):r" stacks/15-firewall/.generated/wireguard-server.json
```

The API key and secret are the `firewall` variable group's secrets in
Semaphore, entered by hand from `.generated/api.env`.

## Limits

- **Not for the firewall's own lifecycle.** With VM 100 down the desktop has
  no network ([0012](../../docs/decisions/0012-desktop-in-lan.md)); stopping,
  replacing or rebuilding the firewall stays a job for the host.
- **Terraform state.** Every stack keeps a local state on the controller
  (`backend "local"`). Semaphore clones the repository for each run, so a
  Terraform template there would not see that state. Until the state moves
  somewhere both can reach, Terraform stays on the command line.
- **Versions.** The image carries its own Ansible (ansible-core 2.20),
  Terraform and OpenTofu; `requirements.txt` pins ansible-core 2.21 for the
  controller. Run a playbook with `--check --diff` from Semaphore before
  trusting it there.
