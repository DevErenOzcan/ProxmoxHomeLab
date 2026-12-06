# 0004 - Data diskleri VM'lerden bağımsız, adlandırılmış

**Durum:** Kabul, 2026-12-04

## Bağlam

Proxmox'ta bağımsız bir disk nesnesi yok: her disk bir VM ID'sine ait, ve bir
VM silinince o ID'yi taşıyan bütün diskler de silinir. Terraform bazı
değişikliklerde VM'i yeniden oluşturur; veri onunla gitmemeli. Eski düzen
bunu hiç açılmayan "tutucu" VM'lerle (9102, 9120, ...) çözüyordu; ağaçta sahte
VM'ler kalabalığı oluşturuyordu.

## Karar

- Data diskleri `config/homelab.yml`'daki tek listeden, host'un Ansible'ıyla
  `vm-9000-<vm>-<ad>` olarak oluşturulur. 9000 diye bir VM yoktur; 9000-9999
  aralığı VM'lere yasak (Terraform modülü de reddeder).
- Terraform diski VM'e yol ile takar, adını diskin seri numarası olarak verir.
- VM içinde disk `/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_<ad>` olarak
  görünür; boşsa bir kez biçimlendirilir, `/var/mnt/<ad>`'a (desktop'un
  `home`'u `/var/home`'a) bağlanır.
- Her uygulamanın durumu kendi diskinde. Docker'ın kendi verisi (imajlar,
  katmanlar) OS diskinde kalır; yeniden indirilebilir.

## Sonuçlar

- Ağaçta yalnızca gerçek VM'ler; diskler `vmdata` → *VM Disks* altında.
- **Tutucu VM'in sağladığı silme kilidi yok:** *Remove* ya da `pvesm free` bir
  data diskini tek adımda siler. Bunu yedekler karşılar
  ([0005](0005-yedek-duzeni.md)).
- Bir VM'e en fazla ~30 SCSI disk takılabilir.
- `vmdata` LVM-thin: diskler yalnızca yazılan kadar yer kaplar.
