# stacks/30-apps - VM 110

Uygulamaların yayınlandığı VM. İşletim sistemi ve uygulama tanımları
[`images/apps`](../../images/apps/README.md) imajından gelir; bu stack
yalnızca VM'i tanımlar:

- 2 çekirdek, 4 GB RAM, 20 GB OS diski (`local-lvm`, yedeklenmez)
- DMZ'de (`vmbr2`), `10.10.20.10`: dışarıya açılacak her şey burada, ve ele
  geçirilse bile LAN'a, ev ağına ya da DMZ'deki komşularına ulaşamaz
- kimlik cloud-init ile: adres, `admin` kullanıcısı, denetleyicinin SSH anahtarı
- data diskleri: `config/homelab.yml`'da `vm: apps` olanlar (henüz yok)

## Çalıştırmak

```bash
terraform init
terraform plan
```

## Sıfırdan

1. Apps imajının qcow2'si host'ta: `/var/lib/vz/import/homelab-apps.qcow2`
   (images workflow'u, `qcow2: true`).
2. `terraform apply`.

## Bilinen eksik

Desktop ev ağında, apps DMZ'de; firewall bugün ev ağından DMZ'ye girişi
engelliyor. Desktop'tan apps'e SSH için firewall'da bir kural gerekir: ağ
kararlarıyla birlikte ele alınacak ([docs/kararlar](../../docs/kararlar)).
