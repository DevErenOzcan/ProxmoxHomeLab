#!/usr/bin/env python3
"""Answer OPNsense's first-boot configuration importer over the serial console.

Runs ON THE PROXMOX HOST, after `terraform apply -var first_boot=true` in
terraform/stacks/15-firewall has created the firewall VM stopped, with the generated
config.xml on a CD. From the controller:

    ssh root@192.168.1.200 python3 - 100 < terraform/stacks/15-firewall/scripts/import-config.py

The nano image has no config.xml of its own, so every boot it waits 7 seconds
on the serial console for a key to start the importer, then asks which device
to import from. This starts the VM, connects to its serial socket first so
that prompt is not missed, answers it with the CD (cd0), retries while the CD
is not ready yet, and waits for the login prompt. Once config.xml is on the
disk the importer never asks again.

Arguments: VMID [DEVICE (cd0)] [LOG (/root/opnsense-import-<vmid>.log)]
Only Python's standard library: the host has nothing else.
"""
import os
import re
import socket
import subprocess
import sys
import time

vmid = sys.argv[1] if len(sys.argv) > 1 else sys.exit(__doc__)
dev = sys.argv[2] if len(sys.argv) > 2 else "cd0"
logpath = sys.argv[3] if len(sys.argv) > 3 else f"/root/opnsense-import-{vmid}.log"
sock_path = f"/var/run/qemu-server/{vmid}.serial0"

status = subprocess.run(["qm", "status", vmid], capture_output=True, text=True, check=True).stdout
if "stopped" not in status:
    sys.exit(f"VM {vmid} is not stopped ({status.strip()}): this only runs on a first boot.")

subprocess.run(["qm", "start", vmid], check=True)
deadline = time.time() + 30
while not os.path.exists(sock_path):
    if time.time() > deadline:
        sys.exit(f"{sock_path} never appeared: does the VM have serial0 = socket?")
    time.sleep(0.2)

s = socket.socket(socket.AF_UNIX)
s.connect(sock_path)
s.settimeout(1)
log = open(logpath, "a")
buf, t0 = "", time.time()


def expect(patterns, timeout):
    """Read until one of the patterns appears; return its index."""
    global buf
    end = time.time() + timeout
    while True:
        for i, p in enumerate(patterns):
            m = re.search(p, buf, re.M)
            if m:
                buf = buf[m.end():]
                print(f"[{time.time() - t0:5.0f}s] {p}", flush=True)
                return i
        if time.time() > end:
            sys.exit(f"timed out waiting for {patterns}; console log: {logpath}")
        try:
            data = s.recv(65536).decode("utf-8", "replace").replace("\r", "")
        except socket.timeout:
            continue
        log.write(data)
        log.flush()
        buf += data


expect([r"Press any key to start the configuration importer"], 900)
s.sendall(b" ")
# Typing the device name before the CD has attached gives "No known partition
# layout"; the importer then asks again.
for _ in range(20):
    expect([r"Select device to import from.*: "], 120)
    time.sleep(1)
    s.sendall(dev.encode() + b"\n")
    i = expect([r"Restoring config\.xml\.\.\.done", r"No known partition layout",
                r"could not be (mounted|found)"], 120)
    if i == 0:
        break
    if i == 2:
        sys.exit(f"the importer could not read {dev}; console log: {logpath}")
    time.sleep(3)
else:
    sys.exit(f"{dev} never became readable; console log: {logpath}")

# The boot banner ends the boot. A login prompt follows only if the serial
# port is the console, which the nano image is but the imported config.xml
# need not keep (on Proxmox 9.3 the serial port went quiet after the banner).
expect([r"^\*\*\* .+: OPNsense .+\*\*\*$", r"login: ?$"], 1500)
print(f"VM {vmid} is up with the imported configuration; console log: {logpath}")
