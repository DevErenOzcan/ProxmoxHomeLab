# stacks/50-runner - the runner phone

`runner`: Forgejo on an old phone in the LAN, where the lab's CI/CD is to run
and be followed
([docs/decisions/0020](../../docs/decisions/0020-forgejo-on-the-runner.md);
[0017](../../docs/decisions/0017-runner-on-the-phone-apps-in-the-lan.md) for
why on a phone). This stack is an Ansible playbook, not Terraform: the phone
is no VM.

- a Xiaomi Redmi Note 9S (8 ARM64 cores, 5.5 GB RAM, 128 GB) running Nura,
  a postmarketOS build: Alpine with systemd and Podman
- plugged into the host's USB port `1-1.1`; its USB network is a port of the
  LAN bridge (`bootstrap/proxmox-host`, role `phone_link`)
- `10.10.10.20`, outside the DHCP pool, `runner.deverenozcan.com` inside;
  `172.16.42.1` stays on the link for recovery

| Port | What | Who |
|---|---|---|
| 443 | Forgejo, `https://runner.deverenozcan.com` | the LAN |
| 2222 | git over SSH, by Forgejo | the LAN |
| 22 | the phone's SSH, user `redmi`, keys | the LAN |
| 5000 | refused at once: the registry mirror that was here (0020) | |

## Running it

From this directory on the controller, with the venv active:

```bash
ansible-playbook site.yml --check --diff
ansible-playbook site.yml
```

## The first account

Forgejo makes the first account that signs up its admin. Registration is open
only for that:

```bash
ansible-playbook site.yml -e forgejo_registration_open=true
```

Sign up on `https://runner.deverenozcan.com/user/sign_up`, then close it:

```bash
ansible-playbook site.yml
```

## The runner

`forgejo-runner.service` takes the jobs labelled `homelab`, two at a time, and
runs them inside its own container. Its image is built on the phone from
`files/forgejo-runner/Containerfile`, `requirements.txt` and the playbooks'
collections: change one, run the playbook, and it is built again (about two
minutes) and restarted. The playbook also registers it with Forgejo.

## The image builder

`builder.service` is a second runner, for the jobs labelled `builder`: it
builds the VMs' OS images ([images/README.md](../../images/README.md)), one job
at a time. It runs straight on the phone as the user `builder`, with rootless
Podman and `qemu-x86_64` for the images' amd64 programs. Its layers are the
cache; what is older than two weeks is removed after each build.

```bash
sudo journalctl -u builder -f
```

## The copy on GitHub

Repository settings, "Mirror settings", a push mirror over SSH: Forgejo makes
the key pair, its public half is a deploy key with write access on GitHub. Each
push is copied at once, and everything again every 8 hours.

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
5. The firewall (`stacks/15-firewall/opnsense`): the name
   `runner.deverenozcan.com`.
6. Forgejo, with "The first account" above.

When the phone is not answering on `10.10.10.20`, from the host:
`ip addr add 172.16.42.2/24 dev vmbr2`, then from the desktop
`ssh -J root@10.10.1.2 redmi@172.16.42.1`, and at the end, on the host,
`ip addr del 172.16.42.2/24 dev vmbr2`.

## What is where

| What | Where | From |
|---|---|---|
| Forgejo's unit and settings | `/etc/containers/systemd/forgejo.container` | `templates/`, git |
| repositories, database, `app.ini` | `/var/mnt/runnerdata/forgejo/data/` | Forgejo |
| the key it encrypts with, the certificate | `/var/mnt/runnerdata/forgejo/secrets/` | made on the phone by the playbook |
| the runner's unit and settings | `/etc/containers/systemd/forgejo-runner.container`, `/var/mnt/runnerdata/forgejo-runner/config/` | `templates/`, git; `token` made on the phone |
| what its jobs keep (Terraform providers) | `/var/mnt/runnerdata/forgejo-runner/data/` | the jobs |
| the builder's unit and settings | `/etc/systemd/system/builder.service`, `/etc/forgejo-builder/` | `templates/`, git; `token` made on the phone |
| the builder's images and layers | `/var/mnt/runnerdata/builder/` | the builds |
| the LAN link | `/etc/systemd/system/runner-link.service` | `templates/`, git |
| the firewall rules | `/etc/nftables.d/{51_usb_inet,60_runner}.nft` | `templates/`, git |

None of it is backed up. Losing `secrets/secret_key` makes the secrets stored
in Forgejo unreadable.

The certificate is self-signed, for 825 days: browsers warn once. To renew
it, delete `cert.pem`, run the playbook and restart `forgejo.service`.

## The phone itself

- **No charge limit:** its charger exposes none, so the battery sits at
  100 %. Look at it now and then; a swollen battery is how it fails.
- **No Wi-Fi, no modem:** Nura's kernel command line keeps the remote
  processors that drive them off. The USB link is all it needs.
- **USB 2.0:** 480 Mbit/s between the phone and the host.
