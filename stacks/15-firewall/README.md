# stacks/15-firewall - VM 100, OPNsense

The firewall every packet between the home network and the lab crosses.
Router-on-a-stick on the single-NIC laptop: its WAN leg is on the home network
(`192.168.1.201`), and one leg on each internal bridge is that segment's
gateway.

| NIC | Bridge | Segment | OPNsense | Address |
|---|---|---|---|---|
| net0 | vmbr0 | WAN | `wan`, vtnet0 | 192.168.1.201 |
| net1 | vmbr1 | LAN | `lan`, vtnet1 | 10.10.10.1 |
| net2 | vmbr2 | DMZ | `opt1`, vtnet2 | 10.10.20.1 |
| net3 | vmbr3 | LAB | `opt2`, vtnet3 | 10.10.30.1 |

Built from nothing with no step at the console
([docs/decisions/0009](../../docs/decisions/0009-firewall-automated-install.md)):

| Layer | What | Where |
|---|---|---|
| Image | the official OPNsense nano image, SHA-256 checked | Terraform, `main.tf` |
| VM | VM 100, four NICs with pinned MACs | Terraform, `main.tf` |
| First boot | `config.xml` from `config/homelab.yml`: interfaces, addresses, gateway, hostname, SSH key, API user, kTLS off, management from the home network | [`tools/opnsense/render-config.py`](../../tools/opnsense/render-config.py), imported by [`import-config.py`](../../tools/opnsense/import-config.py) |
| Configuration | aliases, rules, DNS, DHCP, guest agent | Ansible over the API, [`opnsense/`](opnsense) |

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

## Good to know

- **kTLS must stay off** (`kern.ipc.tls.enable=0`, in `config.xml`): on 26.7
  with it on, API and web responses over 64 KiB arrive broken.
- **The OS disk is still backed up**, until a rebuild from code has been
  done for real.
- A ready-made image with the configuration baked in also works (tried in
  QEMU), but is out of scope for now: it would carry the password and API
  secret hashes and host keys, and must never be published.
