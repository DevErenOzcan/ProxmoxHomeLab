# 0001 - Her VM'in işletim sistemi bir bootc imajı

**Durum:** Kabul, 2026-12-04

## Bağlam

İşletim sistemleri immutable olmalı ve git'te tanımlı olmalı. Bir VM bozulunca
elle hatırlanacak adım kalmamalı; kullanıcının verisi ayrı durduğu sürece OS
istenildiği an baştan kurulabilmeli. Eski düzende Ubuntu desktop Ansible ile
yapılandırılıyordu: elle yapılan her değişiklik bir sonraki kurulumda kayboluyor
ya da git'le kayıyordu.

## Karar

Her VM'in işletim sistemi `images/` altında bir Containerfile'dan üretilen bir
bootc imajıdır. CI build eder, ghcr'ye gönderir; VM `bootc upgrade` ile izler,
`bootc rollback` ile döner. VM'lerin içinde Ansible yok. VM'e özgü kimlik
(adres, kullanıcı, anahtar) imajda değil, cloud-init'te ya da imajdaki MAC'e
bağlı profilde.

## Sonuçlar

- OS'un bütün geçmişi git geçmişidir; herhangi bir commit'in imajına
  `bootc switch` ile dönülebilir.
- `/usr` salt okunur; imajda olmayan bir sistem değişikliği kalıcı değildir.
  `/etc` ve `/var` yazılabilir kalır.
- Her değişiklik bir CI build'i ve bir reboot ister. Sık değişen şeyler
  (uygulamalar) bu yüzden ayrı bir katmanda: [0003](0003-apps-podman-quadlet.md).
- Host'un kendisi (Proxmox) bootc değil; Ansible'da kalır.
