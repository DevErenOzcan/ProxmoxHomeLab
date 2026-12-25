# 0009 - The firewall is built from code, from the official image

**Status:** Accepted, 2026-12-06. Built this way on Proxmox 9.3.1 on 2026-12-07: the image lands in `local:iso/` (Proxmox decompresses downloads only for ISO content) and the OS disk is imported from there through the provider's `file_id`.

## Context

OPNsense (VM 100) was installed by hand and its configuration lived only in
its `config.xml` backup. OPNsense has no cloud-init and no unattended
install. Three ways were looked at:

- **Packer**, driving the installer over the serial console with key
  presses.
- **A ready-made image** with the configuration baked in, built once per
  release.
- **The official nano image + config.xml at first boot.** The nano image is
  already installed (serial console, grows its disk on first boot); with no
  `config.xml` of its own, every boot offers OPNsense's configuration
  importer on the serial console for 7 seconds, which reads `config.xml`
  from a CD, a FAT or a UFS disk.

The third was tried end to end in QEMU on 2026-12-06 against a clean 26.7
nano image, with VM 100's layout (four virtio NICs, same MACs): interfaces,
addresses, gateway, hostname, root password, SSH key, API key, kTLS, the
management rules from `config.xml`; aliases, rules, Unbound DNS, DHCP
and the guest agent over the API. About four minutes from a clean image to a
firewall answering its API.

## Decision

1. **Image:** Terraform downloads the official nano image and checks it
   against the release's SHA-256 (26.7:
   `28d5e2f37e40d87468a924e3006ef10e2ddc6de485b85333d9e3958c84d0cb9d`).
2. **VM:** Terraform, as before.
3. **First boot:** `config.xml` is generated from `terraform/config/homelab.yml`
   (`terraform/stacks/15-firewall/scripts/render-config.py`) on top of OPNsense's own default for
   that release, put on an ISO, and imported at first boot by answering the
   importer over the serial console (`terraform/stacks/15-firewall/scripts/import-config.py`). The
   fallback is restoring it through the web interface with net0 on a
   temporary bridge (`terraform/stacks/15-firewall/scripts/restore-web.sh`).
4. **Configuration:** aliases, rules, DNS, DHCP and the guest agent with
   Ansible over the API (the earlier `opnsense_config` role brought back;
   since 2026-12-25 Terraform, `terraform/stacks/16-firewall-rules`,
   [0021](0021-terraform-or-ansible.md)), values from `terraform/config/homelab.yml`.
5. `kern.ipc.tls.enable=0` is always in `config.xml`: on 26.7 with kTLS on,
   responses over 64 KiB arrive broken (API and web).

A ready-made image with the configuration baked in also worked in QEMU, but
is out of scope for now.

## Consequences

- The firewall can be rebuilt without the console. Secrets (root password,
  API secret) exist only as hashes in the generated `config.xml`, which is
  git-ignored; the API key and secret are kept with the controller's other
  secrets.
- Answers open question 7 of [0007](0007-network-decisions-deferred.md). The
  rules carried into code are the ones the firewall had; the other open
  questions there change them.
- The firewall's OS disk stays in the backups until a rebuild from code has
  been done on Proxmox.
