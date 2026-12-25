#!/bin/bash
# check-reachability.sh - can the home line carry deverenozcan.com's mail?
# (docs/decisions/0014). Reads and connects only; changes nothing.
#
#   bash terraform/stacks/40-mail/scripts/check-reachability.sh [domain] [public IPv4]
#
# Run it from the desktop (or any machine behind the home router). Without an
# address it uses the one the internet sees. It checks:
#   - the public address: not CGNAT, the same from every service (static?)
#   - reverse DNS (PTR) for the address, and that it points back (FCrDNS):
#     without it Gmail and Outlook refuse or junk the mail
#   - the domain's MX, SPF and DMARC records
#   - outgoing TCP 25 (ISPs often block it on home lines)
#   - incoming 25/465/587/993 from outside, through check-host.net's nodes;
#     a connection to your own public address from inside would lie (hairpin
#     NAT), so only the outside result counts
set -uo pipefail

domain=${1:-deverenozcan.com}
public_ip=${2:-}
ports=(25 465 587 993)

for cmd in dig curl jq; do
    command -v "$cmd" >/dev/null || { echo "needs $cmd (bind-utils, curl, jq)" >&2; exit 2; }
done

ok()    { printf '  \e[32mOK\e[0m       %s\n' "$*"; }
bad()   { printf '  \e[31mPROBLEM\e[0m  %s\n' "$*"; }
warn()  { printf '  \e[33mWARNING\e[0m  %s\n' "$*"; }
info()  { printf '           %s\n' "$*"; }
title() { printf '\n== %s\n' "$*"; }

# tcp HOST PORT: 0 when a connection opens; the greeting line goes to $banner.
tcp() {
    banner=$(timeout 8 bash -c "exec 3<>/dev/tcp/$1/$2 && timeout 4 head -c 200 <&3" 2>/dev/null | head -n1 | tr -d '\r')
    timeout 8 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null
}

title "Public address"
seen=()
for url in https://api.ipify.org https://ifconfig.me/ip https://icanhazip.com; do
    ip=$(curl -4 -fsS --max-time 8 "$url" 2>/dev/null | tr -d '[:space:]')
    [ -n "$ip" ] && seen+=("$ip") && info "$url -> $ip"
done
detected=${seen[0]:-}
if [ -z "$detected" ]; then
    bad "no public address found (no internet?)"
elif [ "$(printf '%s\n' "${seen[@]}" | sort -u | wc -l)" -gt 1 ]; then
    warn "the services disagree: ${seen[*]} (several exits, or CGNAT)"
else
    ok "public address: $detected"
fi
case $detected in
    100.6[4-9].*|100.[7-9][0-9].*|100.1[01][0-9].*|100.12[0-7].*)
        bad "$detected is CGNAT (100.64.0.0/10): nothing from outside can reach the line" ;;
esac
if [ -n "$public_ip" ] && [ -n "$detected" ] && [ "$public_ip" != "$detected" ]; then
    bad "the given address ($public_ip) is not the one the line uses ($detected)"
fi
target=${public_ip:-$detected}
info "compare it with yesterday's: a home address that changes cannot hold an MX"

if [ -n "$target" ]; then
    title "Reverse DNS (PTR) - $target"
    ptr=$(dig +short -x "$target" | sed 's/\.$//' | head -n1)
    if [ -z "$ptr" ]; then
        bad "no PTR: big providers refuse or junk mail from this address"
        info "ask the ISP to set it to mail.$domain (needs a static address)"
    else
        info "PTR: $ptr"
        fwd=$(dig +short A "$ptr" | grep -E '^[0-9.]+$')
        if grep -qxF "$target" <<<"$fwd"; then ok "forward-confirmed (FCrDNS): $ptr -> $target"
        else bad "$ptr does not resolve back to $target (${fwd:-no A record}): FCrDNS fails"; fi
        if [[ $ptr != *"$domain" ]]; then
            warn "the PTR is not under $domain; it should be mail.$domain"
        fi
    fi
fi

title "DNS records - $domain"
mx=$(dig +short MX "$domain" | sort -n)
if [ -z "$mx" ]; then
    bad "no MX record (terraform/stacks/90-dns writes it once mail.public_address is set)"
else
    while read -r pri host; do
        host=${host%.}
        a=$(dig +short A "$host" | grep -E '^[0-9.]+$' | tr '\n' ' ')
        info "MX $pri $host -> ${a:-does not resolve}"
        if grep -qw -- "$target" <<<"$a"; then ok "MX $host points at $target"
        else warn "MX $host does not point at $target"; fi
    done <<<"$mx"
fi
spf=$(dig +short TXT "$domain" | tr -d '"' | grep -i '^v=spf1')
if [ -z "$spf" ]; then
    bad "no SPF record"
else
    info "SPF: $spf"
    [ "$(wc -l <<<"$spf")" -gt 1 ] && bad "more than one SPF record: receivers treat that as an error"
fi
dkim=$(dig +short TXT "mail._domainkey.$domain" | tr -d '" ')
if [ -n "$dkim" ]; then ok "DKIM (selector mail) published"; else warn "no DKIM record for selector mail"; fi
dmarc=$(dig +short TXT "_dmarc.$domain" | tr -d '"')
if [ -n "$dmarc" ]; then ok "DMARC: $dmarc"; else warn "no DMARC record"; fi

title "Outgoing connections (from this machine)"
if tcp gmail-smtp-in.l.google.com 25; then
    ok "outgoing 25 open: gmail-smtp-in.l.google.com -> ${banner:-no greeting read}"
else
    bad "outgoing 25 blocked: the ISP blocks it; ask them to lift it (usually only on a static address)"
fi

if [ -n "$target" ]; then
    title "Incoming connections to $target (check-host.net's nodes outside)"
    for p in "${ports[@]}"; do
        id=$(curl -fsS --max-time 15 -H 'Accept: application/json' \
            "https://check-host.net/check-tcp?host=$target:$p&max_nodes=3" 2>/dev/null | jq -r '.request_id // empty')
        if [ -z "$id" ]; then warn "$p: check-host.net did not answer"; continue; fi
        res=""
        for _ in 1 2 3 4 5 6; do
            sleep 3
            res=$(curl -fsS --max-time 15 -H 'Accept: application/json' "https://check-host.net/check-result/$id" 2>/dev/null)
            jq -e 'all(.[]; . != null)' <<<"$res" >/dev/null 2>&1 && break
        done
        open=$(jq '[.[] | select(. != null) | .[0] | select(.time != null)] | length' <<<"$res" 2>/dev/null)
        total=$(jq '[.[] | select(. != null)] | length' <<<"$res" 2>/dev/null)
        if [ "${open:-0}" -gt 0 ]; then ok "$p reachable from outside ($open/$total nodes connected)"
        else bad "$p not reachable from outside (0/${total:-0} nodes connected)"; fi
    done
    info "details: https://check-host.net/check-tcp?host=$target:25"
fi
