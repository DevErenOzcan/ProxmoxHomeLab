# 0002 - Desktop: Bluefin DX (nvidia-open)

**Durum:** Kabul, 2026-12-04

## Bağlam

Desktop VM'i GPU passthrough'lu bir iş istasyonu ve bütün altyapının
denetleyicisi. Ubuntu'nun yavaş olduğu düşünülüyordu; CachyOS önerildi.
Ölçümler yavaşlığın dağıtımdan değil RAM'den geldiğini gösterdi: 8 GB RAM,
swap yok, ve uygulamalar (tarayıcı, editör, Claude) bunun ~6.8 GB'ını tutuyordu
(bkz. zram, MGLRU). Ayrıca NVIDIA modülü kernel güncellemesinde kurulmamıştı.

Şart: immutable olmalı, Proxmox'ta KVM misafiri olarak sorunsuz çalışmalı, GPU
genel amaçlı kullanılabilmeli (oyun değil).

## Karar

Universal Blue'nun `bluefin-dx-nvidia-open` imajı, üzerine kendi Containerfile'ımız.

- **CachyOS değil:** immutable değil, bootc imajı yok; performans avantajının
  çoğu zram/sysctl, ki her dağıtıma uygulanabiliyor.
- **Ubuntu değil:** resmi bootc imajı yok, Ubuntu Core Desktop hazır değil.
- **Bazzite değil:** oyun odaklı.
- **Aurora (KDE) değil:** GNOME'un KVM'de test kapsamı daha geniş, yerleşik
  RDP'si olgun, ve ~300 MB daha az RAM.

## Sonuçlar

- NVIDIA modülü imajda hazır ve imzalı; kernel/modül uyumsuzluğu imajı
  üretenlerin sorunu.
- Secure Boot VM'de kapalı: Universal Blue'nun anahtarını her yeni VM'de elle
  kaydetmek gerekmesin diye.
- Claude Desktop resmi olarak Debian/Ubuntu destekliyor; Flatpak ya da topluluk
  paketi gerekir.
- RAM 12 GB'a çıktı ve zram eklendi.
