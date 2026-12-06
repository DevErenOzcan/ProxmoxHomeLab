# stacks/10-network - the guest bridges

`vmbr1` (LAN), `vmbr2` (DMZ), `vmbr3` (LAB): the internal segments behind the
firewall VM. No physical port, no host address; the only way in or out is the
firewall. `vmbr0` (the home network, `nic0`) is the installer's bridge and
stays out of Terraform: a mistake there cuts the host off the network.

What the bridges cannot say about themselves - the host's IPv6 off on them,
guests in the DMZ and LAB unable to see each other - is in the host's Ansible
(`guest_isolation`). Both read [`config/homelab.yml`](../../config/homelab.yml).

Applied before any VM stack.

```bash
terraform init
terraform plan
```

If the bridges already exist on the host (an older install), import them
first:

```bash
terraform import 'proxmox_network_linux_bridge.guest["lan"]' proxmox:vmbr1
terraform import 'proxmox_network_linux_bridge.guest["dmz"]' proxmox:vmbr2
terraform import 'proxmox_network_linux_bridge.guest["lab"]' proxmox:vmbr3
```
