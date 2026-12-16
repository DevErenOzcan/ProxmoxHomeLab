output "skipped" {
  description = "Records not written because config/homelab.yml has no value for them yet."
  value = compact([
    local.mail.public_address == "" ? "mail A and MX (mail.public_address)" : "",
    local.mail.dkim_public_key == "" ? "DKIM (mail.dkim_public_key)" : "",
  ])
}
