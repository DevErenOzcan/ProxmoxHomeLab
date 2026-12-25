#!/bin/bash
# restore-web.sh URL CONFIG_XML
#
# The fallback to import-config.py: loads config.xml into a factory-fresh
# OPNsense through its web interface, without the console. Logs in with the
# factory password (root/opnsense), restores the file on System >
# Configuration > Backups, and the firewall reboots with it.
#
# A factory-fresh firewall is 192.168.1.1 on its first NIC - the home
# router's address. So for this path net0 goes on a temporary bridge with no
# port first, and this runs from a network namespace on the host attached to
# that bridge (192.168.1.2); net0 goes back to vmbr0 afterwards
# (terraform/stacks/15-firewall/README.md). Not tried on Proxmox yet.
#
# HTTP/2 is required: on 26.7 with kTLS on, HTTP/1.1 responses over 64 KiB
# arrive broken, and the backups page is ~96 KiB.
set -euo pipefail

url=${1%/}
cfg=$2
jar=$(mktemp)
trap 'rm -f "$jar"' EXIT

c() { curl -skf --http2 --noproxy '*' -c "$jar" -b "$jar" "$@"; }
# The page's CSRF token as name=value.
token() { grep -o '<input type="hidden" name="[^"]*" value="[^"]*"' | sed -n '1s/.*name="\([^"]*\)" value="\([^"]*\)"/\1=\2/p'; }

page=$(c "$url/")
t=$(token <<<"$page")
out=$(c "$url/" --data-urlencode "$t" -d usernamefld=root -d passwordfld=opnsense -d login=1)
case $out in *passwordfld*) echo "login failed" >&2; exit 1 ;; esac

page=$(c "$url/diag_backup.php")
t=$(token <<<"$page")
# Not piped into grep -q: grep exiting early would SIGPIPE curl, and pipefail
# would report a successful restore as a failure.
out=$(c "$url/diag_backup.php" -F "$t" -F "conffile=@$cfg;type=text/xml" \
        -F rebootafterrestore=on -F "restore=Restore configuration")
case $out in
  *"configuration has been restored"*) echo "restored, the firewall is rebooting" ;;
  *) echo "restore failed" >&2; exit 1 ;;
esac
