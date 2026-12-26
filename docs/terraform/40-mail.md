# terraform/stacks/40-mail - VM 120

> **Code:** [`terraform/stacks/40-mail/`](../../terraform/stacks/40-mail). Paths and commands below are relative to it.

`mail`: deverenozcan.com's mail server, CentOS Stream 10 with Postfix, Dovecot
and rspamd ([docs/decisions/0014](../decisions/0014-mail-on-the-home-line.md)).
Its OS comes from the [`bootc/mail`](../bootc/mail.md) image; this
stack defines only the VM:

- 2 cores, 1.5 GB RAM, a 20 GB OS disk (`local-lvm`, not backed up)
- in the DMZ (`vmbr3`), `10.10.20.20`: the firewall forwards 25, 465, 587 and
  993 here from the WAN and lets it out on 25 and 443 only
- the `mail` data disk from `terraform/config/homelab.yml` (20 GB, backed up):
  mailboxes, passwords, DKIM key, certificate
- identity by cloud-init: address, user `admin`, the controller's SSH key

## Building from nothing

1. The data disk on the host: `terraform/stacks/05-storage`
   ([how](../pipelines.md#terraform-plan-and-apply); it creates `vm-9000-mail-mail`).
2. The image's qcow2 on the host:
   `/var/lib/vz/import/centos-bootc-mail.qcow2` ([how to make
   it](../bootc/README.md)).
3. terraform-apply for this stack.
4. The firewall: `terraform apply` in `terraform/stacks/16-firewall-rules`
   (port forwards, rules, the inside DNS name).
5. The image's [first boot](../bootc/mail.md#first-boot): DKIM key,
   passwords, Cloudflare token.
6. The public DNS records in Cloudflare, by hand ([dns.md](../dns.md)): a new
   data disk means a new DKIM key.
7. The home router: forward TCP 25, 465, 587, 993 to `192.168.1.201`.
8. The ISP: static address, port 25, PTR
   ([0014](../decisions/0014-mail-on-the-home-line.md#what-only-the-isp-can-give-outside-this-repository));
   [`scripts/check-reachability.sh`](../../terraform/stacks/40-mail/scripts/check-reachability.sh) checks them.
