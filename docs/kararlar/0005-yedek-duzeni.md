# 0005 - Yedek düzeni: veri Intel'de, yedek Samsung'da

**Durum:** Kabul, 2026-12-04

## Bağlam

Eski düzende hiç yedek yoktu; veri tek bir laptopta tek kopyaydı. Host'ta iki
NVMe var. İstenen: sıkıştırılmış yedeklerin, üzerinde açık volume olmayan ayrı
bir yerde durması, ve istenildiği an 32 GB'lık ayrı bir alana kopyalanabilmesi.

## Karar

| Disk | Ne |
|---|---|
| Samsung | Proxmox, OS diskleri (`local-lvm`), `backup` (120 GB, vzdump), `export` (32 GB, bağlı değil) |
| Intel | `vmdata`: yalnızca data diskleri |

- Gece 03:00'te vzdump bütün VM'leri `backup`'a alır, yalnızca yedek bayrağı açık
  disklerle (OS diskleri ve yeniden üretilebilir veri hariç). zstd, snapshot
  modu, 7 gün + 4 hafta.
- `yedek-disari` her VM'in en yeni yedeğini `export` birimine kopyalar; yalnızca
  çalışırken bağlanır.

## Sonuçlar

- Veri ve yedeği farklı fiziksel disklerde: bir NVMe ölünce ikisinden biri gider.
- `export` yedeklerle aynı diskte; laptop'un tamamen kaybına karşı korumaz.
  Bunun için export'un laptop dışına (USB) kopyalanması gerekir.
- 32 GB yalnızca kritik veriye yeter; büyük ve yeniden üretilebilir veri
  (ör. referans veritabanı) yedeklenmez, kaynağı (dump) yedeklenir.
- Terraform state'i ve sırlar denetleyicinin home'unda, yani yedeklenir; ama
  laptop dışında ayrı bir kopyası olmalı.
