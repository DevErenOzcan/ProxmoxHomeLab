# stacks/15-firewall - VM 100, OPNsense

Ev ağı ile lab arasındaki her paketin geçtiği firewall. Tek NIC'li
dizüstünde router-on-a-stick: WAN bacağı ev ağında (`192.168.1.201`), her iç
köprüde bir bacak o segmentin gateway'i.

| NIC | Köprü | Segment | Adres |
|---|---|---|---|
| net0 | vmbr0 | WAN | 192.168.1.201 |
| net1 | vmbr1 | LAN | 10.10.10.1 |
| net2 | vmbr2 | DMZ | 10.10.20.1 |
| net3 | vmbr3 | LAB | 10.10.30.1 |

Bu stack yalnızca VM'i tanımlar. OPNsense'in kendi yapılandırması
(arayüzler, kurallar, DHCP, DNS) şimdilik `config.xml` yedeğinden geri
yüklenir; ağ kararları alınınca koda taşınacak
([docs/kararlar](../../docs/kararlar)). Eski Ansible rolü (`opnsense_config`)
git geçmişinde, `57eef97` commit'inde.

## Sıfırdan

1. `stacks/10-network` uygulanmış olmalı.
2. OPNsense nano imajı host'ta: `/var/lib/vz/import/opnsense-26.7-nano.raw`.
3. `terraform apply`, sonra seri konsoldan (`qm terminal 100`) arayüz
   ataması ve `config.xml`'in geri yüklenmesi.
4. `os-qemu-guest-agent` eklentisini kur, sonra `guest_agent = true`.

Eski kurulumdan kalan VM 100'ü state'e almak:

```bash
terraform import module.firewall.proxmox_virtual_environment_vm.this proxmox/100
```
