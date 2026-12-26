# terraform/stacks/10-network - the guest bridges

> **Code:** [`terraform/stacks/10-network/`](../../terraform/stacks/10-network). Paths and commands below are relative to it.

`vmbr1` (MGMT), `vmbr2` (LAN), `vmbr3` (DMZ): the internal segments behind the
firewall VM. No physical port; the only way in or out is the firewall. The
host's one address here is `10.10.1.2` on MGMT. `vmbr0` (the home network, `nic0`) is the installer's bridge and
stays out of Terraform: a mistake there cuts the host off the network.

What the bridges cannot say about themselves - the host's route to
`10.10.0.0/16` through the firewall, its IPv6 off on them, guests in the DMZ
unable to see each other - is in the host's Ansible (`mgmt_route`,
`guest_isolation`). Both read [`terraform/config/homelab.yml`](../../terraform/config/homelab.yml).

Applied before any VM stack.

```bash
terraform init
terraform plan
```

If the bridges already exist on the host (an older install), import them
first:

```bash
terraform import 'proxmox_network_linux_bridge.guest["mgmt"]' pve:vmbr1
terraform import 'proxmox_network_linux_bridge.guest["lan"]' pve:vmbr2
terraform import 'proxmox_network_linux_bridge.guest["dmz"]' pve:vmbr3
```

A state from before the December 2026 model (lan = vmbr1, dmz = vmbr2,
lab = vmbr3) is moved, in this order, before the first plan:

```bash
terraform state mv 'proxmox_network_linux_bridge.guest["lan"]' 'proxmox_network_linux_bridge.guest["mgmt"]'
terraform state mv 'proxmox_network_linux_bridge.guest["dmz"]' 'proxmox_network_linux_bridge.guest["lan"]'
terraform state mv 'proxmox_network_linux_bridge.guest["lab"]' 'proxmox_network_linux_bridge.guest["dmz"]'
```
