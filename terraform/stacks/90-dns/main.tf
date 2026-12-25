# =============================================================================
# 90-dns - deverenozcan.com's public DNS records, on Cloudflare
# =============================================================================
# Only the records this repository's machines need; anything else in the
# zone is left alone. For now that is the mail server (docs/decisions/0014):
# where mail for the domain goes, and how receivers check that mail from it
# is genuine.
#
#   mail.deverenozcan.com  A    the home line's public address
#   deverenozcan.com       MX   mail.deverenozcan.com (once mail.receive)
#   deverenozcan.com       TXT  SPF: only the MX may send for the domain
#   mail._domainkey        TXT  DKIM public key (rspamd signs with its pair)
#   _dmarc                 TXT  what to do with mail failing both
#
# Values come from terraform/config/homelab.yml (mail:). Records whose value is not
# there yet (public_address, dkim_public_key) are skipped.

module "globals" {
  source = "../../modules/globals"
}

locals {
  domain = module.globals.domain
  mail   = module.globals.mail
}

data "cloudflare_zone" "this" {
  filter = {
    name = local.domain
  }
}

# Never proxied: Cloudflare's proxy carries HTTP, not SMTP or IMAP.
resource "cloudflare_dns_record" "mail_a" {
  count = local.mail.public_address != "" ? 1 : 0

  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.mail.hostname
  type    = "A"
  content = local.mail.public_address
  proxied = false
  ttl     = 3600
  comment = "ProxmoxHomeLab: the mail server (stacks/90-dns)"
}

# Without the A record there is no server to point at: no MX either. Until
# mail.receive, the MX records Cloudflare Email Routing made stay in charge.
# Switching: set receive, apply, then remove Email Routing's MX records
# (route1-3.mx.cloudflare.net) in the dashboard.
resource "cloudflare_dns_record" "mx" {
  count = local.mail.public_address != "" && try(local.mail.receive, false) ? 1 : 0

  zone_id  = data.cloudflare_zone.this.zone_id
  name     = local.domain
  type     = "MX"
  content  = local.mail.hostname
  priority = 10
  ttl      = 3600
  comment  = "ProxmoxHomeLab: mail for the domain goes to the home server"
}

# -all: mail from anywhere but the MX's address and the relay (Brevo,
# docs/decisions/0018) fails SPF. Another sender has to be added here first.
resource "cloudflare_dns_record" "spf" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.domain
  type    = "TXT"
  content = "\"v=spf1 mx include:${local.mail.relay.spf_include} -all\""
  ttl     = 3600
  comment = "ProxmoxHomeLab: SPF, only the MX sends"
}

resource "cloudflare_dns_record" "dkim" {
  count = local.mail.dkim_public_key != "" ? 1 : 0

  zone_id = data.cloudflare_zone.this.zone_id
  name    = "mail._domainkey.${local.domain}"
  type    = "TXT"
  # Longer than one 255-character TXT string: Cloudflare splits it.
  content = "\"v=DKIM1; k=rsa; p=${local.mail.dkim_public_key}\""
  ttl     = 3600
  comment = "ProxmoxHomeLab: DKIM, selector mail (rspamd on the mail server)"
}

resource "cloudflare_dns_record" "dmarc" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = "_dmarc.${local.domain}"
  type    = "TXT"
  content = "\"${local.mail.dmarc}\""
  ttl     = 3600
  comment = "ProxmoxHomeLab: DMARC, reports to dmarc@"
}

# --- The relay mail leaves through (docs/decisions/0018) -----------------------
# Brevo sends as the domain only after it finds its code and its two DKIM
# keys here. Ours (mail._domainkey) still signs every message.
resource "cloudflare_dns_record" "relay_verification" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.domain
  type    = "TXT"
  content = "\"${local.mail.relay.verification}\""
  ttl     = 3600
  comment = "ProxmoxHomeLab: Brevo, the outgoing relay, may send as the domain"
}

resource "cloudflare_dns_record" "relay_dkim" {
  for_each = local.mail.relay.dkim

  zone_id = data.cloudflare_zone.this.zone_id
  name    = "${each.key}.${local.domain}"
  type    = "CNAME"
  content = each.value
  proxied = false
  ttl     = 3600
  comment = "ProxmoxHomeLab: Brevo's DKIM key for the outgoing relay"
}
