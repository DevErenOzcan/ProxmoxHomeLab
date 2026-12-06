# stacks/10-network - misafir köprüleri

`vmbr1` (LAN), `vmbr2` (DMZ), `vmbr3` (LAB): firewall VM'inin arkasındaki iç
segmentler. Fiziksel portları ve host'ta adresleri yok; tek giriş çıkış
firewall'dan. `vmbr0` (ev ağı, `nic0`) kurulumun köprüsüdür ve Terraform'un
dışında kalır: oradaki bir hata host'u ağdan koparır.

Köprülerin kendileri hakkında söyleyemediği şeyler, host'un bu köprülerde
IPv6'sının kapalı olması ve DMZ/LAB'de misafirlerin birbirini görmemesi,
host'un Ansible'ındadır (`guest_isolation`). İkisi de
[`config/homelab.yml`](../../config/homelab.yml)'dan okur.

Her VM stack'inden önce uygulanır.

```bash
terraform init
terraform plan
```

Köprüler host'ta zaten varsa (eski kurulum), önce state'e al:

```bash
terraform import 'proxmox_network_linux_bridge.guest["lan"]' proxmox:vmbr1
terraform import 'proxmox_network_linux_bridge.guest["dmz"]' proxmox:vmbr2
terraform import 'proxmox_network_linux_bridge.guest["lab"]' proxmox:vmbr3
```
