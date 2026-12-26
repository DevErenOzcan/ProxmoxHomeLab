# With kTLS on, API and web responses over 64 KiB arrive broken (OPNsense 26.7).
# config.xml (ansible/firewall) sets it at the first boot, for the API's sake.
resource "opnsense_system_tunable" "ktls" {
  tunable     = "kern.ipc.tls.enable"
  value       = "0"
  description = "kTLS off: API responses over 64 KiB break on 26.7"
}

# It is there already. A rebuilt firewall has another ID: the pencil on System >
# Settings > Tunables, or the API's core/tunables/search_item, shows it.
import {
  to = opnsense_system_tunable.ktls
  id = "ed239fc7-baeb-4b8e-945f-78e539674221"
}
