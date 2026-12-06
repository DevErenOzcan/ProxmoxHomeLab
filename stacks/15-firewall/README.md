# stacks/15-firewall - VM 100, OPNsense

The firewall every packet between the home network and the lab crosses.
Router-on-a-stick on the single-NIC laptop: its WAN leg is on the home network
(`192.168.1.201`), and one leg on each internal bridge is that segment's
gateway.

| NIC | Bridge | Segment | Address |
|---|---|---|---|
| net0 | vmbr0 | WAN | 192.168.1.201 |
| net1 | vmbr1 | LAN | 10.10.10.1 |
| net2 | vmbr2 | DMZ | 10.10.20.1 |
| net3 | vmbr3 | LAB | 10.10.30.1 |

This stack defines only the VM. OPNsense's own configuration (interfaces,
rules, DHCP, DNS) is restored from its `config.xml` backup for now; it moves
into code once the network decisions are made
([docs/decisions](../../docs/decisions)). The old Ansible role
(`opnsense_config`) is in git history, commit `57eef97`.

## Building from nothing

1. `stacks/10-network` must be applied.
2. The OPNsense nano image on the host: `/var/lib/vz/import/opnsense-26.7-nano.raw`.
3. `terraform apply`, then from the serial console (`qm terminal 100`) assign
   the interfaces and restore `config.xml`.
4. Install the `os-qemu-guest-agent` plugin, then set `guest_agent = true`.

To take an existing VM 100 into the state:

```bash
terraform import module.firewall.proxmox_virtual_environment_vm.this proxmox/100
```
