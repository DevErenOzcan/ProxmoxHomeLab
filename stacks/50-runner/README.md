# stacks/50-runner - the runner phone

`runner`: the lab's own services on an old phone in the LAN, a Zot mirror of
`ghcr.io/deverenozcan`, Gatus status checks and Caddy in front of both
([docs/decisions/0016](../../docs/decisions/0016-runner-vm-in-the-lan.md) for
what they are, [0017](../../docs/decisions/0017-runner-on-the-phone-apps-in-the-lan.md)
for why on a phone). This stack is an Ansible playbook, not Terraform: the
phone is no VM.

- a Xiaomi Redmi Note 9S (8 ARM64 cores, 5.5 GB RAM, 128 GB) running Nura,
  a postmarketOS build: Alpine with systemd and Podman
- plugged into the host's USB port `1-1.1`; its USB network is a port of the
  LAN bridge (`bootstrap/proxmox-host`, role `phone_link`)
- `10.10.10.20`, outside the DHCP pool, `runner.deverenozcan.com` inside;
  `172.16.42.1` stays on the link for recovery
- the three services as rootful Quadlet units, the same as in the old runner
  image but for Zot's `arm64` build

| Port | What | Who |
|---|---|---|
| 5000 | the registry mirror, HTTPS, read-only, no login | the LAN and the DMZ |
| 443 | the status page (Gatus), `https://runner.deverenozcan.com` | the LAN |
| 22 | SSH, user `redmi`, keys | the LAN |

Zot and Gatus listen on `127.0.0.1` only; Caddy, on the host network, is the
one thing that faces the network, so the phone's nftables rules
(`templates/60_runner.nft.j2`) see every port.

## Running it

From this directory on the controller, with the venv active:

```bash
ansible-playbook site.yml --check --diff
ansible-playbook site.yml
```

## Building from nothing

1. Flash Nura (or postmarketOS with systemd) on the phone, set the user
   `redmi`, and enable SSH. It comes up on `172.16.42.1` over USB.
2. From the machine it is plugged into: the controller's key, and sudo
   without a password for `redmi` (the playbook's `become`):
   ```bash
   ssh-copy-id redmi@172.16.42.1
   ssh -t redmi@172.16.42.1 'echo "redmi ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/90-redmi && sudo chmod 440 /etc/sudoers.d/90-redmi'
   ```
3. The first play only: the LAN link (address, MAC, gateway, no DHCP server):
   `ansible-playbook site.yml --tags link -e ansible_host=172.16.42.1`. It
   stops at Python, which needs the internet.
4. Plug the phone into the host's port `1-1.1` (not passed to any VM) and run
   the host's `ansible-playbook site.yml --tags phone` in `bootstrap/proxmox-host`.
5. `ansible-playbook site.yml`: Python, the firewall rules, the services. The
   last step copies the CA's root into `images/common/registry-mirror`:
   commit it, and the images trust the mirror after their next build.
6. The firewall (`stacks/15-firewall/opnsense`): the `RUNNER` rules and the
   name `runner.deverenozcan.com`.

When the phone is not answering on `10.10.10.20`, from the host:
`ip addr add 172.16.42.2/24 dev vmbr2 && ssh redmi@172.16.42.1`, then
`ip addr del 172.16.42.2/24 dev vmbr2`.

## The registry mirror

A copy of `ghcr.io/deverenozcan` (`files/etc/zot/config.json`). Nothing is
pushed to it: CI keeps pushing to ghcr.io, and Zot fetches from there:

- **On request**, any `deverenozcan/*` image. A tag already here is checked
  against ghcr.io at most once a minute, so a moved `:prod` or `:latest`
  reaches `podman auto-update` and `bootc upgrade`. If ghcr.io does not answer
  within 10 seconds, the copy here is served.
- **Every 6 hours**, ahead of time, `:latest` and `:prod` of the
  `centos-bootc-*` OS images (`linux/amd64`, for the VMs), so an upgrade does
  not wait for the download.
- **Kept:** `latest`, `prod` and the 5 newest tags of each image; the rest,
  and anything untagged, is collected after a day.

The VMs that use it carry [`common/registry-mirror`](../../images/common/registry-mirror/README.md):
mirror first, ghcr.io if the mirror does not answer.

## The status page

Gatus checks, every minute (`files/etc/gatus/config.yaml`): the Proxmox web
UI, the firewall's DNS, the desktop's SSH, centos-podman's 80 and 443, the
mail ports 25, 465, 587, 993, and the registry. History in SQLite. No alerts
yet: Gatus can send them (e-mail, Telegram, ...) once there is somewhere to
send to. On its own battery, the phone keeps answering when the host is down.

## The CA

Caddy's `local_certs`: its own CA, made on first start, in
`/var/mnt/runnerdata/caddy/data/caddy/pki/authorities/local/`. The root is
valid for 10 years; Caddy renews the server certificate by itself. The images
trust the root for the registry only (`/etc/containers/certs.d`), not
system-wide. The phone's storage is not backed up: a lost phone means a new
CA, whose root the playbook copies into the repository again.

## What is where

| What | Where | From |
|---|---|---|
| Zot, Gatus, Caddy settings | `/etc/{zot,gatus,caddy}` | `files/etc/`, git |
| the three units | `/etc/containers/systemd/` | `files/etc/containers/systemd/`, git |
| the LAN link | `/etc/systemd/system/runner-link.service` | `templates/`, git |
| the firewall rules | `/etc/nftables.d/{51_usb_inet,60_runner}.nft` | `templates/`, git |
| the CA and certificates | `/var/mnt/runnerdata/caddy/` | Caddy |
| check history | `/var/mnt/runnerdata/gatus/` | Gatus |
| mirrored images | `/var/mnt/registry/zot/` | Zot, from ghcr.io |

## The phone itself

- **No charge limit:** its charger exposes none, so the battery sits at
  100 %. Look at it now and then; a swollen battery is how it fails.
- **No Wi-Fi, no modem:** Nura's kernel command line keeps the remote
  processors that drive them off. The USB link is all it needs.
- **USB 2.0:** 480 Mbit/s between the phone and the host.
