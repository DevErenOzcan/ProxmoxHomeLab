#!/usr/bin/env python3
"""Write the firewall's first-boot config.xml, and an ISO holding it.

    terraform/stacks/15-firewall/scripts/render-config.py [--ssh-key ~/.ssh/id_ed25519.pub]

Starts from OPNsense's own default configuration for the release that
terraform/stacks/15-firewall pins, and fills in what terraform/config/homelab.yml says: hostname
and domain, vtnet0-3 assigned as WAN/MGMT/LAN/DMZ with their addresses (the
interface names come from networks[*].if), the WAN gateway, SSH with a key,
an API user for Terraform, kTLS off, anti-lockout off, and HTTPS +
SSH to the firewall from the home network. Everything else (aliases,
rules, DNS, DHCP, the guest agent) is terraform/stacks/16-firewall-rules',
over the API.

Secrets come from the environment and are only ever written as hashes:
    OPNSENSE_ROOT_PASSWORD   required (read -rs OPNSENSE_ROOT_PASSWORD; export it)
    OPNSENSE_API_KEY         } optional: when both are missing a new pair is made
    OPNSENSE_API_SECRET      } and written to terraform/stacks/15-firewall/.generated/api.env

Output, git-ignored: terraform/stacks/15-firewall/.generated/{config.xml,fw-config.iso}.
The ISO is what OPNsense's importer reads (/conf/config.xml on a cd9660 disc);
it is built with xorriso.

Needs PyYAML and bcrypt (the repo's .venv) and xorriso.
"""
import argparse
import base64
import os
import re
import secrets
import subprocess
import sys
import urllib.request
import xml.etree.ElementTree as ET
from ipaddress import ip_network
from pathlib import Path

import bcrypt
import yaml

STACK = Path(__file__).resolve().parents[1]
REPO = STACK.parents[2]
OUT = STACK / ".generated"
DEFAULT_XML = "https://raw.githubusercontent.com/opnsense/core/{version}/src/etc/config.xml.sample"
API_USER, API_UID = "automation", 2000
# GUI descriptions; the internal names (wan, lan, optN) are networks[*].if.
DESCR = {"home": "WAN"}


def opnsense_version() -> str:
    """The release terraform/stacks/15-firewall/variables.tf pins, so both stay in step."""
    text = (STACK / "variables.tf").read_text()
    m = re.search(r'variable "opnsense_version".*?default\s*=\s*"([^"]+)"', text, re.S)
    if not m:
        sys.exit("opnsense_version not found in terraform/stacks/15-firewall/variables.tf")
    return m.group(1)


def bcrypt_hash(secret: str) -> str:
    # PHP's password_verify wants the $2y$ prefix. bcrypt only reads the first
    # 72 bytes, and PHP cuts longer input there silently; bcrypt>=5 refuses it
    # instead, so it is cut here the same way (an API secret is 80 chars).
    return bcrypt.hashpw(secret.encode()[:72], bcrypt.gensalt(10)).decode().replace("$2b$", "$2y$", 1)


def sub(parent, tag, text=None):
    e = ET.SubElement(parent, tag)
    if text is not None:
        e.text = str(text)
    return e


def setx(parent, tag, text):
    e = parent.find(tag)
    if e is None:
        e = sub(parent, tag)
    e.text = str(text)
    return e


def api_credentials():
    key, secret = os.environ.get("OPNSENSE_API_KEY"), os.environ.get("OPNSENSE_API_SECRET")
    if key and secret:
        return key, secret
    if key or secret:
        sys.exit("Set both OPNSENSE_API_KEY and OPNSENSE_API_SECRET, or neither.")
    key, secret = secrets.token_urlsafe(60), secrets.token_urlsafe(60)
    env = OUT / "api.env"
    env.write_text(f"OPNSENSE_API_KEY={key}\nOPNSENSE_API_SECRET={secret}\n")
    env.chmod(0o600)
    print(f"new API key and secret written to {env} (keep a copy with the other secrets)")
    return key, secret


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--ssh-key", default=str(Path.home() / ".ssh" / "id_ed25519.pub"),
                   help="public key allowed to log in as root (default: %(default)s)")
    a = p.parse_args()

    root_password = os.environ.get("OPNSENSE_ROOT_PASSWORD")
    if not root_password:
        sys.exit("OPNSENSE_ROOT_PASSWORD is not set: read -rs OPNSENSE_ROOT_PASSWORD && export OPNSENSE_ROOT_PASSWORD")
    ssh_key = Path(a.ssh_key).expanduser().read_text().strip()

    OUT.mkdir(mode=0o700, exist_ok=True)
    hl = yaml.safe_load((REPO / "terraform" / "config" / "homelab.yml").read_text())
    version = opnsense_version()
    with urllib.request.urlopen(DEFAULT_XML.format(version=version), timeout=30) as r:
        root = ET.fromstring(r.read())
    api_key, api_secret = api_credentials()

    fw, home = hl["vms"]["firewall"], hl["networks"]["home"]

    # --- system: name, time zone, root, SSH, the API user ---------------------
    sysn = root.find("system")
    setx(sysn, "hostname", fw["name"])
    setx(sysn, "domain", hl["domain"])
    setx(sysn, "timezone", "Europe/Istanbul")
    rootuser = next(u for u in sysn.findall("user") if u.findtext("name") == "root")
    setx(rootuser, "password", bcrypt_hash(root_password))
    setx(rootuser, "authorizedkeys", base64.b64encode(ssh_key.encode()).decode())
    ssh = sysn.find("ssh") if sysn.find("ssh") is not None else sub(sysn, "ssh")
    setx(ssh, "enabled", "enabled")
    setx(ssh, "permitrootlogin", "1")
    api = sub(sysn, "user")
    for k, v in [("name", API_USER), ("descr", "API user for configuration as code (stacks/15-firewall/opnsense)"),
                 ("scope", "user"), ("groupname", "admins"),
                 # Never used to log in: a random password nobody knows.
                 ("password", bcrypt_hash(secrets.token_urlsafe(32))),
                 ("apikeys", f"{api_key}|{bcrypt_hash(api_secret)}"), ("uid", API_UID)]:
        sub(api, k, v)
    admins = next(g for g in sysn.findall("group") if g.findtext("name") == "admins")
    sub(admins, "member", API_UID)
    setx(sysn, "nextuid", API_UID + 1)

    # --- interfaces: networks[*].firewall_nic -> vtnetN ----------------------
    ifs = root.find("interfaces")
    for child in list(ifs):
        ifs.remove(child)
    for key, net in hl["networks"].items():
        e = sub(ifs, net["if"])
        sub(e, "enable", "1")
        sub(e, "if", f"vtnet{net['firewall_nic']}")
        sub(e, "descr", DESCR.get(key, key.upper()))
        prefix = ip_network(net["cidr"]).prefixlen
        if key == "home":
            sub(e, "ipaddr", fw["address"])
            sub(e, "subnet", prefix)
            sub(e, "gateway", "WAN_GW")
            # The WAN *is* a private network here: blocking private or bogon
            # sources on it would lock the home network out.
            sub(e, "blockpriv", "0")
            sub(e, "blockbogons", "0")
        else:
            sub(e, "ipaddr", net["gateway"])
            sub(e, "subnet", prefix)

    # --- default gateway: the home router -------------------------------------
    opn = root.find("OPNsense")
    gw = sub(sub(opn, "Gateways"), "gateway_item")
    for k, v in [("disabled", 0), ("name", "WAN_GW"), ("interface", "wan"), ("ipprotocol", "inet"),
                 ("gateway", home["gateway"]), ("defaultgw", 1), ("monitor_disable", 1),
                 ("priority", 255), ("weight", 1)]:
        sub(gw, k, v)

    # --- anti-lockout off: on LAN only the desktop reaches the GUI (LAN 10,
    # 16-firewall-rules). The home network keeps its way in on WAN below.
    webgui = sysn.find("webgui") if sysn.find("webgui") is not None else sub(sysn, "webgui")
    setx(webgui, "noantilockout", "1")

    # --- kTLS off: on 26.7 API responses over 64 KiB arrive broken with it ----
    sysctl = root.find("sysctl") if root.find("sysctl") is not None else sub(root, "sysctl")
    item = sub(sysctl, "item")
    sub(item, "tunable", "kern.ipc.tls.enable")
    sub(item, "value", "0")
    sub(item, "descr", "kTLS off: API responses over 64 KiB break on 26.7")

    # --- the default DHCP serves 192.168.1.x on LAN; 16-firewall-rules sets it
    dnsmasq = root.find("dnsmasq")
    if dnsmasq is not None:
        root.remove(dnsmasq)

    # --- management from the home network: HTTPS and SSH to the firewall -----
    # Without these the API is unreachable and 16-firewall-rules cannot run.
    rules = opn.find("Firewall/Filter/rules")
    # The sample's "Default allow LAN (IPv6) to any" rules would pass the LAN
    # everywhere ahead of 16-firewall-rules' rules: the LAN gets only those.
    for r in list(rules):
        if r.findtext("interface") == "lan":
            rules.remove(r)
    for port in ("443", "22"):
        r = sub(rules, "rule")
        for k, v in [("enabled", 1), ("statetype", "keep"), ("sequence", 5), ("action", "pass"),
                     ("quick", 1), ("interface", "wan"), ("direction", "in"), ("ipprotocol", "inet"),
                     ("protocol", "tcp"), ("source_net", home["cidr"]), ("destination_net", "(self)"),
                     ("destination_port", port),
                     ("description", f"Management from the home network ({port})")]:
            sub(r, k, v)

    # --- write -----------------------------------------------------------------
    # No first-run wizard: the configuration is complete.
    wizard = root.find("trigger_initial_wizard")
    if wizard is not None:
        root.remove(wizard)
    ET.indent(root)
    xml = OUT / "config.xml"
    xml.write_text('<?xml version="1.0"?>\n' + ET.tostring(root, encoding="unicode") + "\n")
    xml.chmod(0o600)

    iso = OUT / "fw-config.iso"
    subprocess.run(["xorriso", "-as", "mkisofs", "-quiet", "-R", "-V", "OPNSENSE_CONFIG",
                    "-o", str(iso), "-graft-points", f"/conf/config.xml={xml}"], check=True)
    iso.chmod(0o600)
    print(f"OPNsense {version}: {xml.relative_to(REPO)} and {iso.relative_to(REPO)}")


if __name__ == "__main__":
    main()
