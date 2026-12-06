# stacks/20-desktop - VM 102

İş istasyonu ve denetleyici. İşletim sistemi [`images/desktop`](../../images/desktop/README.md)
imajından gelir; bu stack yalnızca VM'in donanımını tanımlar:

- q35 + OVMF, Secure Boot kapalı, 8 çekirdek, 12 GB RAM
- iGPU (birincil ekran), RTX 3050 Ti, iGPU'nun ses fonksiyonları ve 8 USB portu
  passthrough
- OS diski 60 GB (`local-lvm`, yedeklenmez), data diskleri `home` (200 GB,
  yedeklenir) ve `postgres` (50 GB, yedeklenmez)
- ev ağında, sabit MAC; IP'yi imajdaki NetworkManager profili verir
  (`192.168.1.202`)

## Çalıştırmak

```bash
terraform init
terraform plan
```

**Desktop'tan, desktop'u durduracak ya da yeniden oluşturacak bir değişiklik
uygulama:** apply kendi çalıştığı makineyle birlikte biter. Plan'da VM 102 için
"must be replaced" ya da yeniden başlatma gerektiren bir değişiklik varsa,
başka bir makineden (ya da host'tan) uygula.

## Sıfırdan

1. Host hazır olmalı: `bootstrap/proxmox-host` (GPU passthrough ve data
   diskleri dahil).
2. Desktop imajının qcow2'si host'ta: `/var/lib/vz/import/homelab-desktop.qcow2`
   (images workflow'u, `qcow2: true`).
3. `terraform apply`.

İlk açılışta boş data diskleri biçimlendirilir ve home'lar oluşturulur. Eski
bir home diski takılıysa olduğu gibi bağlanır.

VM 102 başka bir state'te ya da elle oluşturulmuş olarak zaten varsa önce
state'e al:

```bash
terraform import module.desktop.proxmox_virtual_environment_vm.this proxmox/102
```
