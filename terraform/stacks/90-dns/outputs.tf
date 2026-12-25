output "skipped" {
  description = "Records not written because terraform/config/homelab.yml has no value for them yet."
  value = compact([
    local.mail.public_address == "" ? "mail A and MX (mail.public_address)" : "",
    local.mail.public_address != "" && !try(local.mail.receive, false) ? "MX (mail.receive is false)" : "",
    local.mail.dkim_public_key == "" ? "DKIM (mail.dkim_public_key)" : "",
  ])
}
