# Desktop imajı (Bluefin DX + NVIDIA)

Desktop VM'inin (102) işletim sistemi, git'te tanımlı bir bootc imajı. Temel
imaj Universal Blue'nun `bluefin-dx-nvidia-open:stable` imajı: GNOME,
geliştirici araçları (Docker, Podman, VS Code), imzalı açık NVIDIA modülü.
Bu dizin onun üzerine yalnızca bu makineye özgü olanı ekler; `../common`
bütün imajların ortak parçalarıdır. `/usr` salt okunurdur: imajda olmayan bir
sistem değişikliği bir sonraki imajda kaybolur.

| Dosya | Ne yapar |
|---|---|
| `Containerfile` | temel imaj, `qemu-guest-agent`, birimleri etkinleştirme, `bootc container lint` |
| `../common/files/usr/libexec/data-disk-mkfs` | boş bir data diskine bir kez ext4 atar; dolu diske asla dokunmaz |
| `../common/files/usr/libexec/home-init` | boş home diskinde kullanıcıların home'larını oluşturur, SELinux etiketler |
| `../common/files/etc/systemd/zram-generator.conf` | RAM'in yarısı kadar zram swap, zstd |
| `../common/files/usr/lib/sysctl.d/90-zram.conf` | zram'e uygun bellek ayarları |
| `../common/files/usr/lib/tmpfiles.d/mglru.conf` | MGLRU `min_ttl_ms=1000`: donmak yerine OOM |
| `files/usr/lib/systemd/system/var-home.mount` | `home` data diski → `/var/home` |
| `files/usr/lib/systemd/system/var-mnt-postgres.mount` | `postgres` data diski → `/var/mnt/postgres` |
| `files/usr/share/containers/systemd/postgres.container` | salt okunur referans veritabanı (Quadlet) |
| `files/etc/dconf/db/local.d/00-homelab` | GNOME varsayılanları (Türkçe klavye, koyu tema, RDP, ...) |
| `files/etc/NetworkManager/system-connections/home-lan.nmconnection` | VM 102'nin MAC'ine bağlı sabit IP: `192.168.1.202` |

## Diskler

| Disk | Nerede | Ne | Yedek |
|---|---|---|---|
| OS (`local-lvm`) | `/`, `/var` | sistem, Docker'ın kendi verisi (`/var/lib/docker`) | hayır: imajdan üretilir |
| `home` (`vmdata`) | `/var/home` (= `/home`) | ayarlar, projeler, repo checkout'u, Terraform state, `~/data/init.sql.gz` | evet |
| `postgres` (`vmdata`) | `/var/mnt/postgres` | yüklenmiş referans veritabanı | hayır: dump'tan yeniden yüklenir |

Diskler VM'e seri numarası adları olarak gelir
(`/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_<ad>`). Boşsa ilk açılışta ext4
ile biçimlendirilir; üzerinde bir şey varsa olduğu gibi bağlanır.

Docker volume'ları `/var/lib/docker` altında, yani OS diskinde durur ve
yedeklenmez. Saklanması gereken container verisi bind mount ile home'a
(`~/containers/<uygulama>`) ya da kendi data diskine konur.

## Referans veritabanı

`postgres.container` (Quadlet, rootful Podman): PostgreSQL 17, yalnızca
`127.0.0.1:5432`, her işlem salt okunur (`default_transaction_read_only=on`).
İlk açılışta veri dizini boşsa `~/data` içindeki `*.sql.gz` dosyalarını
yükler (6 GB, bir saatten uzun sürebilir), sonra bir daha okumaz.

```bash
systemctl status postgres
journalctl -u postgres -f
psql -h 127.0.0.1 -U postgres
```

Yeniden yüklemek için:

```bash
sudo systemctl stop postgres
sudo rm -rf /var/mnt/postgres/data
sudo systemctl start postgres
```

## Güncelleme

1. `images/desktop/` ya da `images/common/` altında değişikliği yap, `main`'e
   push'la.
2. GitHub Actions (`images`) imajı build eder, imzalar ve
   `ghcr.io/deverenozcan/homelab-desktop` adresine `:latest` ve `:<sha>`
   etiketleriyle gönderir.
3. VM'de:

   ```bash
   sudo bootc upgrade
   sudo systemctl reboot
   ```

Bluefin'in kendi güncellemeleri de aynı yoldan gelir: workflow her hafta
kendiliğinden çalışır.

## Geri alma

```bash
sudo bootc rollback
```

```bash
sudo bootc switch ghcr.io/deverenozcan/homelab-desktop:<sha>
```

`rollback` bir önceki imaja döner; `switch` git geçmişindeki herhangi bir
commit'in imajına geçer. Açılış menüsünde de önceki imaj seçilebilir.

## Sıfırdan kurulum

Workflow'u `qcow2: true` ile elle çalıştır: imajdan önyüklenebilir bir qcow2
üretir ve artifact olarak yükler. `ubuntu` kullanıcısı (UID 1000) denetleyicinin
SSH anahtarıyla gelir; şifresi `DESKTOP_PASSWORD_HASH` secret'ından
(`openssl passwd -6` çıktısı), repoda yok.

qcow2'yi host'a `/var/lib/vz/import/homelab-desktop.qcow2` olarak koy, sonra
[`stacks/20-desktop`](../../stacks/20-desktop/README.md).

Secure Boot VM'de kapalı (Terraform), bu yüzden Universal Blue'nun imza
anahtarını kaydetmek gerekmez.
