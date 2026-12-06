# 0003 - Uygulamalar: CentOS Stream 10 + Podman Quadlet + auto-update

**Durum:** Kabul, 2026-12-04

## Bağlam

Uygulamaların yayınlanacağı bir makine gerekiyor. Host tek bir 24 GB'lık
dizüstü. Kubernetes iyi biliniyor, ama tek host'ta yüksek erişilebilirlik
anlamsız; kontrol düzlemi (ve Argo CD) RAM'in önemli bir kısmını yer.

## Karar

- **Apps VM:** CentOS Stream 10 bootc, 2 vCPU, 4 GB RAM, DMZ'de.
- **Uygulamalar:** Podman Quadlet birimleri, imajın içinde
  (`/usr/share/containers/systemd`). Süpervizör systemd.
- **Deploy:** uygulama repolarının CI'ı `:<sha>` üretir, onaydan sonra `:prod`'u
  ona taşır. VM'de `podman-auto-update` 3 dakikada bir `:prod`'u kontrol eder,
  değiştiyse çeker ve yeniden başlatır; sağlıksız açılırsa geri döner.
- **Önde Caddy:** port yayınlayan tek container.
- **Geliştirme desktop'ta Compose ile** (hızlı, tek dosya); yayın apps'te
  Quadlet ile.

Değerlendirilip seçilmeyenler:

- **Kubernetes (k3s) + Argo CD:** tek node'da ~1.5 GB ek RAM, bakımı gereken bir
  katman daha. Uygulama sayısı ya da ikinci bir fiziksel makine bunu
  gerektirdiğinde yeniden değerlendirilir.
- **VM'de self-hosted GitHub runner:** GitHub workflow'larına VM'de yetkili
  komut çalıştırma imkânı verir; repoya yazabilen VM'de kod çalıştırır.
- **Kendi yazdığımız pull agent:** auto-update aynı işi hazır yapıyor.

## Sonuçlar

- Platform (imaj) nadiren ve reboot ile değişir; uygulamalar reboot olmadan.
- Çalışan sürüm bilgisi git'te değil registry tag'inde; `:<sha>` etiketleri ve
  CI geçmişi izlenebilirliği sağlar.
- İmzalama: cosign; VM'deki policy açık anahtar eklenince imzasız imajı
  reddeder.
