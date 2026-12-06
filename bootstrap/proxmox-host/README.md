# bootstrap/proxmox-host - Proxmox sunucusunun kendisi

`pve1`: Ryzen 7 5800H dizüstünde Proxmox VE 9. Ev ağında `192.168.1.200`,
node adı `proxmox`. Bu dizin host'un işletim sistemini Ansible ile kurar.
VM, köprü ya da VM diski oluşturmaz; onlar Terraform'un işidir
([`stacks/`](../../stacks)). Tek istisna, hiçbir VM'e ait olmayan **data
diskleri**dir: Terraform'un bunlar için bir kaynağı olmadığı için burada
oluşturulur.

| Dosya | Ne |
|---|---|
| `site.yml` | playbook: aşağıdaki her şey, sırayla |
| `host_vars/pve1.yml` | yalnızca bu makineye özgü ayarlar |
| `../../config/homelab.yml` | Terraform ile ortak bilgiler: ağlar, VM ID'leri, data diskleri |
| `inventory.yml` | denetleyicinin host'a nasıl ulaştığı: `root@192.168.1.200`, SSH |
| `roles/` | her konu için bir rol (tablo aşağıda) |
| `ansible.cfg`, `requirements.yml` | Ansible ayarları, rollerin ihtiyaç duyduğu collection'lar |

| Tag | Rol | Ne yapar |
|---|---|---|
| `base` | `pve_repos` | enterprise repolarını kapatır, no-subscription reposunu açar |
| `base` | `base_packages` | dist-upgrade, derleme araçları, *çalışan* kernel'in header'ları |
| `storage` | `pve_storage` | `local`'in içerik tipleri; Samsung'da `backup` ve `export` birimleri; Intel'de LVM-thin `vmdata`; data diskleri |
| `backup` | `pve_backup` | gece yedek işi; `yedek-disari` komutu |
| `network` | `guest_isolation` | host'un misafir köprülerinde IPv6'sı kapalı; DMZ ve LAB'de misafirler birbirini göremez |
| `firewall` | `pve_firewall` | host'un firewall'u: GUI ve SSH yalnızca yöneten makinelere. **Varsayılan kapalı.** |
| `gpu` | `gpu_passthrough` | IOMMU açık, iki GPU (ve Wi-Fi kartı) `vfio-pci`'ye bağlı |
| `gpu` | `vendor_reset` | AMD iGPU'nun VM başlatmaları arasında sıfırlanabilmesi için DKMS modülü |
| `gpu` | `pve_common` | iki GPU rolünün paylaştığı GRUB/initramfs handler'ları |
| `laptop` | `laptop_lid` | kapak kapalıyken host çalışmaya devam eder |

## Çalıştırmak

Bu dizinden, denetleyicide (desktop VM), reponun venv'i aktifken:

```bash
ansible-playbook site.yml --check --diff
```

```bash
ansible-playbook site.yml
```

Önce bak, sonra uygula: `--check --diff` hiçbir şeyi değiştirmez, neyin
değişeceğini gösterir. Bir kısmı için `--tags`, ör. `--tags storage`.

**Bir çalıştırma host'u yeniden başlatabilir.** Yeni kernel, GRUB, kernel
modülü ya da initramfs değişince son play bir dakika sonra reboot planlar;
bütün VM'ler, **denetleyici de**, onunla kapanır. İstemiyorsan
`-e pve_reboot_after_converge=false`.

## Disk düzeni

```
Samsung 512 GB (sistem)                     Intel 660p 512 GB
  pve VG                                      vmdata VG
    root     96 GB  /                           data  LVM-thin  -> "vmdata"
    swap      8 GB                                vm-9000-desktop-home      200 GB
    data     thin   -> "local-lvm"                vm-9000-desktop-postgres   50 GB
                    OS diskleri, EFI, cloud-init  ...
    backup  120 GB  /srv/backup -> "backup"
    export   32 GB  bağlı değil, yedek-disari
```

- **OS diskleri** (`local-lvm`) imajdan üretilir, atılabilir ve yedeklenmez
  (firewall'unki hariç, yapılandırması koda taşınana kadar).
- **Data diskleri** (`vmdata`) kalıcıdır. `config/homelab.yml`'daki listeden
  `vm-9000-<vm>-<ad>` adıyla oluşturulurlar. 9000 diye bir VM yoktur ve
  olmamalıdır: Proxmox bir VM'i silerken yalnızca o VM'in ID'sini taşıyan
  diskleri siler, dolayısıyla bu diskler hiçbir VM'le birlikte silinmez.
  Ağaçta VM olarak görünmezler, yalnızca `vmdata` → *VM Disks* altında.
- **Yedekler** (`backup`) Samsung'da, korudukları veri Intel'de. Bir NVMe
  ölürse ikisinden biri gider, ikisi birden asla.
- **Export** (`export`, 32 GB) yalnızca `yedek-disari` çalışırken bağlanır;
  her VM'in en yeni yedeğini tutar.

**Uyarı:** data diskini koruyan tutucu bir VM yok. `vmdata` → *VM Disks* →
*Remove* ya da `pvesm free` bir data diskini tek adımda ve geri dönüşsüz
siler. Bunun karşılığı yedeklerdir.

### Data diski eklemek

`config/homelab.yml` → `data_disks.disks` listesine bir satır ekle, sonra:

```bash
ansible-playbook site.yml --tags storage --check --diff
```

```bash
ansible-playbook site.yml --tags storage
```

Sonra VM'in stack'inde `terraform plan` diski takılacak olarak gösterir.

### Data diskini büyütmek

Rol hiçbir diski büyütmez ya da küçültmez. Büyütmek için önce
`config/homelab.yml`'da `size_gb`'yi artır, sonra diski VM'e takılıyken
host'ta büyüt (yeni toplam boyut):

```bash
lvextend -L 300G vmdata/vm-9000-desktop-home
```

```bash
qm rescan --vmid 102
```

Ardından VM içinde dosya sistemini büyüt (`resize2fs` / `xfs_growfs`).
Terraform plan'ı yeni boyutla uyumlu olmalı, değişiklik göstermemeli.

## Yedekler

Gece 03:00'te `homelab-data` işi bütün VM'leri `backup` deposuna alır,
**yalnızca `backup` bayrağı açık disklerle**: OS diskleri ve yeniden
üretilebilir data diskleri (ör. `postgres`) dışarıda kalır. Tek istisna
firewall'un OS diski: OPNsense'in yapılandırması henüz git'te değil. zstd sıkıştırma,
snapshot modu (VM durmaz; guest agent dosya sistemlerini o an dondurur), 7
günlük ve 4 haftalık saklama.

Export birimine kopyalamak, host'ta:

```bash
yedek-disari --dry-run
```

```bash
yedek-disari
```

Her VM'in en yeni yedeği kopyalanır, eskileri silinir; sığmazsa hiçbir şey
değişmez.

## Host'un firewall'u

`pve_firewall` rolü `/etc/pve/firewall/cluster.fw`'yu yazar: GUI (8006) ve
SSH (22) yalnızca desktop'tan (`.202`) ve firewall VM'inin WAN'ından
(`.201`, LAN buradan NAT'lanır). Ev ağındaki diğer her cihaz dışarıda kalır.

**Varsayılan kapalı** (`pve_firewall_enabled: false`). Yanlış bir adres
denetleyiciyi host'tan kilitler; geri dönmenin tek yolu dizüstünün kendi
klavyesi: `pve-firewall stop`. Açmadan önce:

1. Desktop'un adresinin gerçekten `192.168.1.202` olduğunu doğrula.
2. Host'ta bir konsol (dizüstü ekranı) hazır olsun.
3. `host_vars/pve1.yml`'da `pve_firewall_enabled: true`, sonra
   `--tags firewall`.
4. Desktop'tan `https://192.168.1.200:8006` ve SSH'ı dene; başka bir
   cihazdan erişilemediğini doğrula.

Doğrulanmamış bir nokta: Proxmox'un yerleşik yönetim kuralları
`local_network` takma adını kullanıyor; bu dosya onu host'un kendisine
daraltıyor. Bunun kümede ek bir etkisi olmadığı (tek node) varsayılıyor,
denenmedi.

## Sıfırdan kurulum

### 1. Firmware

Dizüstünün firmware ayarlarında CPU sanallaştırmasını (AMD SVM) ve IOMMU'yu
aç. GPU passthrough ikisini de ister.

### 2. Proxmox VE kurulumu

Proxmox VE 9 kurulumunu başlat:

| Soru | Cevap |
|---|---|
| Hedef disk | **Samsung 512 GB**, ext4 |
| Gelişmiş: `swapsize` / `maxroot` | `8` / `96` |
| Gelişmiş: `minfree` | `160`: `backup` ve `export` birimleri için boş bırakılır |
| Hostname | `proxmox` - Terraform'un beklediği node adı |
| Yönetim arayüzü | `nic0` (Realtek RTL8111), tek kablolu NIC |
| IP | `192.168.1.200/24` |
| Gateway / DNS | `192.168.1.1` / `192.168.1.1` |

**Intel 660p'yi kurulumun dışında tut.** `vmdata` olacak, ve yeniden
kurulmuş bir host'ta üzerinde zaten data diskleri vardır.

### 3. Denetleyiciyi içeri al

```bash
ssh-copy-id root@192.168.1.200
```

### 4. Host'u kur

```bash
ansible-playbook site.yml --check --diff
```

Taze kurulumda dry run çoğu görevi "changed" gösterir; `base_packages` ve
`vendor_reset` hata yerine not basar (dry run repoları yazmaz). Sonra iki
adımda, önce repolar ve paketler (vendor-reset'in DKMS derlemesi kernel
header'larına ihtiyaç duyar):

```bash
ansible-playbook site.yml --tags base
```

```bash
ansible-playbook site.yml
```

### 5. Intel diski

Rol yalnızca **boş** ya da zaten `vmdata`'nın fiziksel birimi olan bir diski
kullanır; başka bir şey varsa durur ve hiçbir şeyi silmez. Daha önce
kullanılmış bir diski bilerek silmek gerekir. **Önce ne olduğuna bak**,
yalnızca gidebilecekse sil:

```bash
lsblk -f /dev/disk/by-id/nvme-INTEL_SSDPEKNW512GZL_PHKA215401EP512A
```

```bash
wipefs -a /dev/disk/by-id/nvme-INTEL_SSDPEKNW512GZL_PHKA215401EP512A
```

Sonra `--tags storage`.

### 6. Kontrol

```bash
grep -o 'amd_iommu=on iommu=pt' /proc/cmdline
lspci -nnk -s 01:00.0 | grep 'driver in use'      # vfio-pci
dkms status -m vendor-reset                       # çalışan kernel için kurulu
nft list table bridge guest_isolation             # vmbr2 ve vmbr3 için iki kural
pvesm status                                      # local, local-lvm, backup, vmdata
pvesm list vmdata                                 # data diskleri
pvesh get /cluster/backup                         # homelab-data işi
```

İkinci bir `ansible-playbook site.yml` hiçbir şey değiştirmemeli (yeni paket
çıktıysa dist-upgrade dışında).

## Bilmekte fayda var

- **`--check`'in söyleyemedikleri.** Dry run repoları yazmaz, paketler eksik
  görünür; roller hata yerine not basar. Taze bir host'ta `vmdata` henüz
  yokken data disklerinin listesi okunamaz, hepsi "oluşturulacak" görünür.
- **Host'a giden metinler süs değildir.** Rollerin dosya başlıkları yazdıkları
  dosyalara gider; GPU dosyalarında bir değişiklik yeni initramfs ve reboot
  demektir. `ansible_managed`'ı da değiştirme.
- **`proxmox-default-headers` yok.** PVE'nin varsayılan kernel'ini izler,
  çalışanı değil.
- **`vfio_virqfd` yok.** Kernel 6.2'de `vfio`'ya katıldı.
- **Host'un `vmbr1`-`vmbr3`'te adresi yok, IPv6 link-local dahil.** Olsaydı
  her misafir firewall'dan geçmeden host'un 22, 8006 ve 111'ine ulaşırdı.
- **Facts yalnızca `ansible_facts` altında** (`inject_facts_as_vars` kapalı).
