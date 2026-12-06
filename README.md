# ProxmoxHomeLab

deverenozcan.com'un kendi donanımında barındırılan altyapısı: tek bir
Proxmox dizüstü, üzerinde birkaç VM, **hepsi kod olarak**. Bir makine
bozulduğunda elle hatırlanacak hiçbir adım olmamalı; bu repo, makineyi ve
üzerindeki her VM'i sıfırdan yeniden kurmaya yeter.

## Ne nerede

| Dizin | Ne | Araç |
|---|---|---|
| [`config/homelab.yml`](config/homelab.yml) | ortak bilgiler: ağlar, VM ID'leri ve adresleri, data diskleri | Ansible ve Terraform okur |
| [`bootstrap/proxmox-host/`](bootstrap/proxmox-host/README.md) | Proxmox host'unun işletim sistemi: depolama, yedek, GPU passthrough, host firewall | Ansible |
| [`modules/`](modules) | Terraform modülleri: `globals` (config'in Terraform hâli), `proxmox-vm` (her VM'in ortak kalıbı) | Terraform |
| [`stacks/`](stacks) | VM'ler ve köprüler, her biri kendi state'iyle | Terraform |
| [`images/`](images) | VM'lerin işletim sistemleri: bootc imajları | Containerfile, GitHub Actions |
| [`tools/`](tools) | host'ta ya da denetleyicide elle çalıştırılan küçük komutlar | bash |
| [`docs/`](docs) | ağ haritası, kararlar (ADR) | |

Kural: **Terraform'un yapabildiği her şey Terraform'da**, Ansible yalnızca
host'un kendi işletim sistemi için (paketler, GRUB, vfio, LVM). VM'lerin
içinde Ansible yok: her VM'in işletim sistemi git'te tanımlı bir bootc
imajıdır ve `bootc upgrade` ile güncellenir.

Her stack ayrı bir Terraform state'idir. Desktop'ta yapılan bir değişiklik
firewall'a dokunamaz; bir `terraform apply` yalnızca kendi dizinindekini
değiştirir.

```
stacks/
  10-network/   vmbr1-vmbr3 köprüleri
  15-firewall/  VM 100, OPNsense
  20-desktop/   VM 102, iş istasyonu ve denetleyici
  30-apps/      VM 110, uygulamalar (Podman + Quadlet)
  90-dns/       (yer tutucu)
```

## Veri sınıfları

| Sınıf | Ne | Nerede | Kaybolursa |
|---|---|---|---|
| 1 | git'ten yeniden üretilebilen her şey: host ayarı, VM'ler, OS imajları, uygulama tanımları | bu repo, ghcr.io | yeniden kur |
| 2 | durum: home dizinleri, uygulama verileri | `vmdata`'daki data diskleri | **yedekten dön** |
| 3 | Terraform state'i ve sırlar (Proxmox şifresi, token'lar) | yalnızca denetleyicide, git'te asla | elle yedeklenmeli |

Sınıf 2 gece `backup` deposuna yedeklenir; `yedek-disari` en yeni yedekleri
32 GB'lık export birimine kopyalar. Sınıf 3 için ayrı bir kopya senin
sorumluluğunda: denetleyicinin home'u bir data diskinde olduğu için o da
yedeklenir, ama state ve sırların **laptop dışında** bir kopyası olmalı.

## Sıfırdan kurulum sırası

1. **Host:** [bootstrap/proxmox-host/README.md](bootstrap/proxmox-host/README.md):
   Proxmox kurulumu, sonra `ansible-playbook site.yml`. Depolama, data
   diskleri ve yedek işi burada oluşur.
2. **Köprüler ve firewall:** `stacks/10-network`, sonra `stacks/15-firewall`
   (OPNsense yapılandırması `config.xml` yedeğinden).
3. **İmajlar:** GitHub Actions desktop ve apps imajlarını üretir; qcow2'leri
   host'un `local:import/` dizinine konur (her stack'in README'si).
4. **Desktop:** `stacks/20-desktop`. Bu VM denetleyicidir; bundan sonraki
   her şey ondan çalışır.
5. **Apps:** `stacks/30-apps`.

İlk desktop'tan önce bir denetleyici yoktur: 1-4 arası adımlar başka bir
Linux makinesinden (ya da host'un kendisinden) çalıştırılır.

## Denetleyici

Her şey desktop VM'den çalışır (`192.168.1.202`, ev ağında, firewall'un
dışında). Repo onun home'unda, yani bir data diskinde durur: checkout,
Terraform state'leri ve sırlar yeniden kurulan bir VM'de yerinde kalır.

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
. .venv/bin/activate
ansible-galaxy collection install -r bootstrap/proxmox-host/requirements.yml
```

Terraform, Proxmox'a `root@pam` olarak bağlanır (ham PCI ID ile passthrough
API token'ıyla yapılamıyor). Şifre ortam değişkeninden gelir, dosyaya
yazılmaz:

```bash
export PROXMOX_VE_USERNAME=root@pam
read -rs PROXMOX_VE_PASSWORD && export PROXMOX_VE_PASSWORD
```

## Alışkanlıklar

- Önce bak: `ansible-playbook --check --diff`, `terraform plan`.
- Sürümler sabit: `requirements.txt`, `.terraform.lock.hcl`, imaj digest'leri.
- Yorumlar *neden*i anlatır; ne yapıldığı koddan okunur.
- Git'te sır yok: `*.tfvars`, `*.tfstate`, `.env` yok sayılır.
