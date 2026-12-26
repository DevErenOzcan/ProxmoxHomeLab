# ansible/firewall - the firewall's first boot

> **Code:** [`ansible/firewall/`](../../ansible/firewall). Paths and commands below are relative to it.

Builds VM 100, OPNsense, from nothing: one command, no step at the console
([docs/decisions/0009](../decisions/0009-firewall-automated-install.md)).
**Only for a firewall that does not exist.** With a VM of its ID on the host
the playbook stops before it changes anything; a running firewall is changed
in [`16-firewall-rules`](../terraform/16-firewall-rules.md).

| Step | What | Who |
|---|---|---|
| 1 | `config.xml` from `terraform/config/homelab.yml`, on an ISO on the host | [`templates/config.xml.j2`](../../ansible/firewall/templates/config.xml.j2) |
| 2 | the VM, stopped, that ISO in its CD drive | Terraform, [`15-firewall`](../terraform/15-firewall.md) |
| 3 | the first start: answers OPNsense's importer on the serial console | [`files/import-config.py`](../../ansible/firewall/files/import-config.py) |
| 4 | the CD out, the ISO deleted, the API tried with Terraform's key | Terraform, Ansible |

## Before

- `terraform/stacks/10-network` is applied.
- The controller is on the home network: without a firewall there is no way
  into the lab. Terraform calls the host by its MGMT address, so it needs a
  route there:

  ```bash
  sudo ip route add 10.10.1.0/24 via 192.168.1.200
  ```

- `PROXMOX_VE_USERNAME` (`root@pam`) and `PROXMOX_VE_PASSWORD` are in the
  environment, and the SSH key the host knows is in the SSH agent: Terraform
  imports the image over SSH.

## Run it

From this directory, with the venv active; about five minutes and a download:

```bash
ansible-playbook site.yml
```

It asks for a password for the firewall's root, and keeps it nowhere. The API
key for Terraform is made on the first run, in
`terraform/stacks/16-firewall-rules/.generated/api.env` (git-ignored), and used
again if the file is there. Keep a copy with the other secrets.

If it fails half way, look at the console's log on the host
(`/root/opnsense-import-100.log`). To start over, remove the half-built VM:

```bash
cd ../../terraform/stacks/15-firewall && terraform destroy -target module.firewall
```

## After

1. Rules, DNS, DHCP, guest agent:
   [`16-firewall-rules`](../terraform/16-firewall-rules.md).
2. The guest agent on in Proxmox: a plain `terraform apply` in
   `terraform/stacks/15-firewall`. Proxmox restarts the VM to add the agent's
   port (`qm agent 100 ping`).

Tried on 2026-12-26 with a second VM on a bridge of its own, up to the API
answering.
