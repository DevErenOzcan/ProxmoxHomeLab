# Apps imajı (CentOS Stream 10 + Podman Quadlet)

Uygulamaların yayınlandığı VM'in (110, DMZ) işletim sistemi. İki katman var,
farklı hızlarda değişirler:

| Katman | Ne | Nasıl gelir |
|---|---|---|
| Platform | bu imaj: CentOS Stream 10 bootc, Podman, Caddy, firewalld, Quadlet dosyaları | git → CI → `bootc upgrade` + reboot (nadiren) |
| Uygulamalar | her uygulamanın kendi container imajı | app repo CI → `:prod` tag'i → `podman auto-update`, **reboot yok** |

## Dosyalar

| Dosya | Ne yapar |
|---|---|
| `Containerfile` | temel imaj, guest agent, cloud-init, firewalld, zram |
| `files/usr/share/containers/systemd/apps.network` | bütün uygulamaların ortak ağı |
| `files/usr/share/containers/systemd/caddy.container` | port yayınlayan tek container: 80/443, hostname'e göre yönlendirme |
| `files/etc/caddy/Caddyfile` | yönlendirme kuralları |
| `files/usr/share/containers/systemd/hello.container` | örnek uygulama, ve her gerçek uygulamanın kalıbı |
| `files/usr/lib/systemd/system/podman-auto-update.timer.d/` | auto-update günde bir yerine **3 dakikada bir** |
| `files/etc/firewalld/zones/public.xml` | HTTP(S) herkese, SSH yalnızca LAN'dan ve denetleyiciden |
| `files/usr/share/homelab/policy.json` | ghcr.io/deverenozcan için cosign imzası zorunlu (anahtar eklenince) |
| `files/etc/containers/registries.d/` | imzaların registry'de nerede aranacağı |

VM'in kimliği (IP, kullanıcı, SSH anahtarı) imajda değil, Terraform'un
cloud-init'inde ([`stacks/30-apps`](../../stacks/30-apps/README.md)): aynı imaj
birden fazla VM'de çalışabilir.

## Uygulama yayınlamak

Uygulama kendi reposunda yaşar ve ortak release pipeline'ını çağırır:

```yaml
jobs:
  release:
    uses: DevErenOzcan/ProxmoxHomeLab/.github/workflows/app-release.yml@main
    with:
      image: myapp
      test: make test
    secrets: inherit
```

test → build → `ghcr.io/deverenozcan/myapp:<sha>` → cosign imzası →
`production` ortamında onay → `:prod`. `:<sha>` hiç değişmez; `:prod`
hareketlidir ve deploy'un kendisidir.

Bu repoda bir kez, `files/usr/share/containers/systemd/myapp.container`:

```ini
[Container]
Image=ghcr.io/deverenozcan/myapp:prod
Network=apps.network
UserNS=auto
HealthCmd=wget -q -O /dev/null http://127.0.0.1:8080/health
Notify=healthy
AutoUpdate=registry
```

ve `Caddyfile`'a bir site bloğu. Bu platform değişikliğidir (imaj, reboot);
sonraki her sürüm yalnızca `:prod`'un hareketidir.

### Auto-update nasıl çalışır

`podman-auto-update.timer` 3 dakikada bir, `AutoUpdate=registry` olan her
birim için registry'deki tag'in digest'ini çalışan container'ınkiyle
karşılaştırır. Farklıysa yeni imajı çeker ve birimi yeniden başlatır. Birim
sağlıklı ayağa kalkamazsa (`Notify=healthy`) eski imaja döner.

```bash
podman auto-update --dry-run
journalctl -u podman-auto-update
```

### Geri almak

`app-rollback` workflow'u `:prod`'u eski bir `:<sha>`'ya geri çevirir; VM 3
dakika içinde ona döner.

### Kalıcı veri

Bir uygulamanın verisi kendi data diskinde durur:

1. `config/homelab.yml` → `data_disks`: `{ vm: apps, name: myapp, size_gb: 10, backup: true }`
2. Host'ta `ansible-playbook site.yml --tags storage`, sonra `stacks/30-apps`'te
   `terraform apply` (disk takılır).
3. İmajda bir `var-mnt-myapp.mount` (desktop'taki `var-mnt-postgres.mount`
   gibi), `systemctl enable` ile.
4. Quadlet'te `RequiresMountsFor=/var/mnt/myapp` ve
   `Volume=/var/mnt/myapp:/data:Z`.

## Özel registry

ghcr paketleri özelse VM'in okuma yetkisi olmalı: yalnızca `read:packages`
yetkili bir token, `/etc/containers/auth.json`'da. Git'e girmez; şimdilik elle
konur:

```bash
sudo podman login ghcr.io --authfile /etc/containers/auth.json
```

## İmzalar

`policy.json`, `ghcr.io/deverenozcan` altındaki her imaj için cosign imzası
ister, ama yalnızca açık anahtar imajdaysa devreye girer (yoksa her çekme
başarısız olurdu). Açmak için:

```bash
cosign generate-key-pair
```

`cosign.key` ve şifresi GitHub'da `COSIGN_PRIVATE_KEY` / `COSIGN_PASSWORD`
secret'ları olur (bu repoda ve app repolarında); `cosign.pub`
`files/etc/pki/containers/homelab-cosign.pub` olarak commit'lenir. Sonraki
imajdan itibaren imzasız bir imaj VM'de çalışmaz. **Sıra önemli:** önce
imzalı imajlar, sonra anahtar; yoksa mevcut imzasız `:prod`'lar çekilemez.
