#!/usr/bin/env python3
"""OPNsense settings the Terraform provider cannot write (extras.tf).

    extras.py https://<firewall>        OPNSENSE_API_KEY, OPNSENSE_API_SECRET

Changes only what differs. Standard library only.
"""
import base64
import json
import os
import ssl
import sys
import time
import urllib.error
import urllib.request

BASE = sys.argv[1].rstrip("/") + "/api/"
KEY = f"{os.environ['OPNSENSE_API_KEY']}:{os.environ['OPNSENSE_API_SECRET']}"
AUTH = "Basic " + base64.b64encode(KEY.encode()).decode()
TLS = ssl._create_unverified_context()  # the firewall's self-signed certificate


def call(path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(BASE + path, data=data, headers={"Authorization": AUTH})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, context=TLS, timeout=60) as r:
        return json.load(r)


def save(path, body):
    result = call(path, body)
    if result.get("result") != "saved":
        sys.exit(f"{path}: {result}")


def snat_mode(want):
    modes = call("firewall/source_nat/get")["filter"]["general"]["snat_mode"]
    now = [k for k, v in modes.items() if v["selected"]]
    if now != [want]:
        save("firewall/source_nat/set", {"filter": {"general": {"snat_mode": want}}})
        call("firewall/source_nat/apply", {})
        print(f"changed: source NAT mode {now} -> {want}")


def guest_agent():
    def settings():
        try:
            return call("qemuguestagent/settings/get")
        except urllib.error.HTTPError as e:
            if e.code == 404:  # the plugin is not installed
                return None
            raise

    if settings() is None:
        call("core/firmware/install/os-qemu-guest-agent", {})
        for _ in range(30):
            time.sleep(10)
            if settings() is not None:
                break
        else:
            sys.exit("os-qemu-guest-agent did not install in 5 minutes")
        print("changed: guest agent plugin installed")
    if settings()["qemuguestagent"]["general"].get("Enabled") != "1":
        save("qemuguestagent/settings/set", {"qemuguestagent": {"general": {"Enabled": "1"}}})
        call("qemuguestagent/service/reconfigure", {})
        print("changed: guest agent on")


snat_mode("hybrid")
guest_agent()
print("extras are in line")
