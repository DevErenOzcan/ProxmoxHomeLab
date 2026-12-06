# 0007 - Dışa açılma ve ağ kararları ertelendi

**Durum:** Açık, 2026-12-06

## Bağlam

Mevcut segmentler korunuyor: `vmbr0` ev ağı, `vmbr1` LAN, `vmbr2` DMZ, `vmbr3`
LAB; hepsi OPNsense arkasında, DMZ ve LAB'den içeri yol yok, komşular
birbirini görmüyor. Yeniden yazımda içeri doğru hiçbir trafik eklenmedi.

## Açık sorular

1. **Dışa açılma:** apps internete açık mı olacak? Cloudflare Tunnel mi, ev
   router'ında port yönlendirme mi, yalnızca VPN mi?
2. **Posta:** SMTP (25) tünele girmiyor ve ev ISS'leri genellikle engelliyor.
   Port yönlendirme mi, dışarıda bir relay mi?
3. **Uzaktan erişim:** OPNsense'te WireGuard mı, Tailscale mı?
4. **Desktop → apps:** desktop ev ağında, apps DMZ'de; firewall bugün ev
   ağından DMZ'ye girişi engelliyor. SSH ve uygulamaların içeriden test
   edilmesi için bir kural gerekir.
5. **DNS:** uygulama adları içeriden doğrudan Caddy'ye mi (split-horizon)?
6. **DMZ'nin dışa çıkışı:** her port mu, yalnızca 443/53/123 mü?
7. **OPNsense yapılandırması koda:** eski Ansible rolü (`57eef97`) mi,
   Terraform provider'ı mı?
8. **Ağ haritası:** `config/homelab.yml`'dan üretilip CI'da doğrulanması.

Bunlar karara bağlanınca her biri kendi ADR'ı olur.
