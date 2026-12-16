# stacks/15-firewall - VM 100, OPNsense

The firewall every packet between the home network and the lab crosses.
Router-on-a-stick on the single-NIC laptop: its WAN leg is on the home network
(`192.168.1.201`), and one leg on each internal bridge is that segment's
gateway.

| NIC | Bridge | Segment | OPNsense | Address |
|---|---|---|---|---|
| net0 | vmbr0 | WAN | `wan`, vtnet0 | 192.168.1.201 |
| net1 | vmbr1 | MGMT | `opt3`, vtnet1 | 10.10.1.1 |
| net2 | vmbr2 | LAN | `lan`, vtnet2 | 10.10.10.1 |
| net3 | vmbr3 | DMZ | `opt1`, vtnet3 | 10.10.20.1 |

`opt2` was LAB until December 2026 and is not reused. The rules are the ones
in [docs/network/network-map-2026-12.html](../../docs/network/network-map-2026-12.html)
([docs/decisions/0013](../../docs/decisions/0013-network-model-2026-12.md)).

Built from nothing with no step at the console
([docs/decisions/0009](../../docs/decisions/0009-firewall-automated-install.md)):

| Layer | What | Where |
|---|---|---|
| Image | the official OPNsense nano image, SHA-256 checked | Terraform, `main.tf` |
| VM | VM 100, four NICs with pinned MACs | Terraform, `main.tf` |
| First boot | `config.xml` from `config/homelab.yml`: interfaces, addresses, gateway, hostname, SSH key, API user, kTLS off, anti-lockout off, management from the home network | [`tools/opnsense/render-config.py`](../../tools/opnsense/render-config.py), imported by [`import-config.py`](../../tools/opnsense/import-config.py) |
| Configuration | aliases, rules, source NAT, port forwards (mail), WireGuard, DNS and its overrides, DHCP, guest agent | Ansible over the API, [`opnsense/`](opnsense) |

The version is pinned in `variables.tf` (`opnsense_version`,
`opnsense_image_sha256`). It only matters when the VM is created; a running
firewall updates itself.

## Building from nothing

Done for real on Proxmox 9.3.1 on 2026-12-07, after the host was
reinstalled: every step below, in order, with no step at the console. The
second Ansible run reported no change.

Prerequisites: `stacks/10-network` applied; the controller's venv with
`requirements.txt`, and `xorriso`.

1. **config.xml.** The root password from the keyboard, never a file:

   ```bash
   read -rs OPNSENSE_ROOT_PASSWORD && export OPNSENSE_ROOT_PASSWORD
   ```

   ```bash
   python3 tools/opnsense/render-config.py --ssh-key ~/.ssh/id_ed25519.pub
   ```

   It writes `stacks/15-firewall/.generated/` (git-ignored): `config.xml`,
   `fw-config.iso`, and, the first time, `api.env` with a new API key and
   secret. Keep a copy of `api.env` with the other secrets.

2. **The VM, stopped, with the ISO in its CD drive:**

   ```bash
   terraform init
   terraform apply -var first_boot=true -var guest_agent=false
   ```

   The host downloads, checks and decompresses the image itself
   (`local:iso/opnsense-<version>-nano.img`: Proxmox decompresses a download
   only for ISO content, so it cannot go to `local:import/`).

3. **The import.** On the host, OPNsense's importer is answered over the
   serial console; this starts the VM and waits for the login prompt
   (a few minutes):

   ```bash
   ssh root@192.168.1.200 python3 - 100 < tools/opnsense/import-config.py
   ```

   It returns at the boot banner (`*** fw.deverenozcan.com: OPNsense ...`).
   The console log stays on the host in `/root/opnsense-import-100.log`.

4. **Take the CD out** (and the ISO off the host):

   ```bash
   terraform apply -var guest_agent=false
   ```

5. **Rules, DNS, DHCP, guest agent**, from `opnsense/`:

   ```bash
   ansible-galaxy collection install -r requirements.yml
   set -a; . ../.generated/api.env; set +a
   ansible-playbook site.yml --check --diff
   ansible-playbook site.yml
   ```

6. **Guest agent on in Proxmox:** a plain `terraform apply` (the default is
   on). Proxmox restarts the VM to add the agent's port; the plugin is
   already enabled and starts with it (`qm agent 100 ping`).

### If the importer path fails: restore through the web interface

A factory-fresh OPNsense comes up as `192.168.1.1` on net0, which is the home
router's address. So for this path net0 goes on a temporary bridge with no
port, the host joins that bridge from a network namespace as `192.168.1.2`,
and [`tools/opnsense/restore-web.sh`](../../tools/opnsense/restore-web.sh)
logs in with the factory password and restores `config.xml`. net0 goes back
to `vmbr0` afterwards. Tried in QEMU, not on Proxmox.

## Taking over the running VM 100

The existing firewall was built by hand. To manage it from this stack without
rebuilding it:

```bash
terraform import module.firewall.proxmox_virtual_environment_vm.this pve/100
```

The plan then also shows the image download (harmless: the file is only
used when a VM is created). The API layer (`opnsense/site.yml`) needs an API
key on the running firewall: create one under System > Access > Users and put
it in `.generated/api.env`. Its baseline check stops before writing anything
if the running firewall's hostname or interfaces differ from what
`render-config.py` would set.

## Remote access (WireGuard)

A full tunnel home from anywhere
([docs/decisions/0013](../../docs/decisions/0013-network-model-2026-12.md)).
The firewall listens on UDP `51820` on its WAN leg; a device in the tunnel
(`10.10.30.0/24`) reaches the desktop (`10.10.10.11`, SSH and RDP) and the
internet, which sees the home's public address. Nothing else: not the host,
not the firewall, not the DMZ, not the home network; the DMZ apps are reached
from the desktop. Settings:
`config/homelab.yml`, `remote_access.wireguard`. The instance, peers, rules
and source NAT are written by the usual `opnsense/site.yml` run.

### Once, outside this repository

1. **Is the line reachable at all?** Compare the WAN address on the home
   router's status page with what `curl -4 ifconfig.me` says from home. If
   they differ, or the router's is in `100.64.0.0/10`, the ISP uses CGNAT and
   no port forward will ever arrive: ask the ISP for a public IPv4 address.
2. **Port forward** on the home router: UDP `51820` to `192.168.1.201`.

### Adding a device

1. On the device, make its key pair. The WireGuard app does it (*Add empty
   tunnel*); on Linux `wg genkey | tee private.key | wg pubkey`. The private
   key stays there.
2. Put its **public** key in `config/homelab.yml` under
   `remote_access.wireguard.peers`, with a free address, and run
   `opnsense/site.yml` (`--check --diff` first). A peer with an empty
   `public_key` is skipped.
3. The device's tunnel:

   ```ini
   [Interface]
   PrivateKey = <the device's own private key>
   Address = 10.10.30.2/32
   DNS = 1.1.1.1

   [Peer]
   PublicKey = <public_key from .generated/wireguard-server.json>
   Endpoint = <the home's public address>:51820
   AllowedIPs = 0.0.0.0/0
   PersistentKeepalive = 25
   ```

   A public DNS server: the firewall's own resolver is not open to the
   tunnel. Speed is bounded by the home connection's upload.

Then `ssh` and RDP to `10.10.10.11` work from anywhere; from the desktop, the
host (`10.10.1.2`), the firewall and the DMZ.

### Good to know

- The instance's key pair is in `.generated/wireguard-server.json` on the
  controller (git-ignored), made the first time the role creates the
  instance. Keep a copy with `api.env`: with it, a rebuilt firewall gets the
  same key and no device has to change.
- The first `--check` run before the instance exists can stop at the VPN
  rules: the `wireguard` interface group only appears with the instance. Run
  it for real once, then `--check` again.
- When VM 100 is down, there is no way in.
- The public address can change; until a DDNS name exists, update the
  device's `Endpoint` by hand.
- A company network may block outgoing UDP, and a managed laptop may not let
  you install or turn on a tunnel without an administrator.

## Good to know

- **kTLS must stay off** (`kern.ipc.tls.enable=0`, in `config.xml`): on 26.7
  with it on, API and web responses over 64 KiB arrive broken.
- **The OS disk is still backed up**, until a rebuild from code has been
  done for real.
- A ready-made image with the configuration baked in also works (tried in
  QEMU), but is out of scope for now: it would carry the password and API
  secret hashes and host keys, and must never be published.
