# 0006 - NAS yok, her VM'e kendi blok diski

**Durum:** Kabul, 2026-12-04

## Bağlam

Diskler bir depolama VM'i (TrueNAS, OpenMediaVault) üzerinden NFS/SMB ile mi
paylaşılmalı, yoksa her VM kendi diskini mi yönetmeli?

## Karar

Her VM'e Proxmox'tan kendi sanal diski; misafir işletim sistemi biçimlendirir
ve bağlar ([0004](0004-bagimsiz-data-diskleri.md)). NAS yok.

## Sonuçlar

- Ağa ve başka bir VM'e bağımlılık yok; bir VM'in diski diğerini etkilemez;
  Proxmox yedeği ve snapshot'ı doğrudan çalışır.
- Tek host'ta bir NAS VM'i fazladan RAM (ZFS ile 8 GB+) ve tek arıza noktası
  olurdu; veritabanları, Samba AD ve posta dizinleri NFS'te sorun çıkarır.
- İki VM aynı veriyi paylaşamaz. Gerçekten gerekirse yalnızca o dizin NFS ya da
  virtiofs ile paylaşılır.
