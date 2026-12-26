#!/usr/bin/python3
"""Draws the phone's live state on its screen, dimmed, every few seconds.

The page is laid out landscape and turned 90 degrees counterclockwise so that
it reads sideways on the portrait panel. The text console is detached from the
framebuffer first, so the login prompt and kernel messages do not draw over it.

    status-screen.py BRIGHTNESS SERVICE...
    status-screen.py --png FILE SERVICE...   (one frame to a file, for a look)
"""
import collections
import glob
import os
import socket
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H = 2400, 1080
PERIOD = 5
FB = Path("/sys/class/graphics/fb0")
BATTERY = Path("/sys/class/power_supply/qcom_qg")
BACKLIGHT = Path("/sys/class/backlight/backlight")

BG = (10, 6, 24)
PANEL = (24, 14, 48)
DIM = (130, 110, 170)
TEXT = (225, 215, 255)
CYAN = (80, 230, 255)
PINK = (255, 70, 200)
GREEN = (80, 230, 140)
AMBER = (255, 190, 70)
RED = (255, 80, 90)


def font(size, bold=False):
    names = ["JetBrainsMono-Bold.ttf" if bold else "JetBrainsMono-Regular.ttf",
             "DejaVuSansMono-Bold.ttf" if bold else "DejaVuSansMono.ttf",
             "DroidSansMono.ttf"]
    for name in names:
        hits = glob.glob(f"/usr/share/fonts/**/{name}", recursive=True)
        if hits:
            return ImageFont.truetype(hits[0], size)
    return ImageFont.load_default(size)


F_HUGE, F_BIG, F_MID, F_TXT, F_SMALL = (font(150, True), font(96, True), font(60, True),
                                        font(46), font(36))


def read(path, default=None):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return default


class Sampler:
    def __init__(self):
        self.cpu_prev = self._cpu()
        self.net_prev = (self._net(), time.monotonic())
        self.cpu_hist = collections.deque(maxlen=120)

    @staticmethod
    def _cpu():
        f = [int(v) for v in read("/proc/stat").splitlines()[0].split()[1:]]
        idle = f[3] + f[4]
        return sum(f), idle

    @staticmethod
    def _net():
        rx = tx = 0
        for line in read("/proc/net/dev").splitlines()[2:]:
            name, data = line.split(":", 1)
            if name.strip() in ("lo",) or name.strip().startswith(("podman", "veth")):
                continue
            v = data.split()
            rx += int(v[0])
            tx += int(v[8])
        return rx, tx

    def sample(self):
        s = {}
        total, idle = self._cpu()
        dt, di = total - self.cpu_prev[0], idle - self.cpu_prev[1]
        self.cpu_prev = (total, idle)
        s["cpu"] = 100.0 * (1 - di / dt) if dt else 0.0
        self.cpu_hist.append(s["cpu"])
        s["load"] = read("/proc/loadavg").split()[:3]

        temps = [int(read(z + "/temp", "0")) / 1000 for z in glob.glob("/sys/class/thermal/thermal_zone*")
                 if read(z + "/type", "").startswith(("cpu", "x86_pkg"))]
        s["temp"] = max(temps) if temps else None

        mem = {l.split(":")[0]: int(l.split()[1]) for l in read("/proc/meminfo").splitlines()}
        s["mem"] = (mem["MemTotal"] - mem["MemAvailable"], mem["MemTotal"])
        s["swap"] = (mem["SwapTotal"] - mem["SwapFree"], mem["SwapTotal"])
        st = os.statvfs("/")
        s["disk"] = ((st.f_blocks - st.f_bavail) * st.f_frsize, st.f_blocks * st.f_frsize)

        (rx, tx), now = self._net(), time.monotonic()
        (prx, ptx), pt = self.net_prev
        self.net_prev = ((rx, tx), now)
        s["net"] = ((rx - prx) / (now - pt), (tx - ptx) / (now - pt))

        s["uptime"] = float(read("/proc/uptime").split()[0])
        cap = read(BATTERY / "capacity")
        s["bat"] = None if cap is None else {
            "cap": int(cap),
            "v": int(read(BATTERY / "voltage_now", "0")) / 1e6,
            "t": int(read(BATTERY / "temp", "0")) / 10,
            "ma": int(read(BATTERY / "current_now", "0")) / 1000,
        }
        return s


def services(names):
    if not names:
        return []
    out = subprocess.run(["systemctl", "is-active", *names], capture_output=True, text=True).stdout.split()
    return list(zip(names, out + ["?"] * (len(names) - len(out))))


def human(n, unit="B"):
    for p in ["", "K", "M", "G", "T"]:
        if abs(n) < 1024 or p == "T":
            return f"{n:.1f} {p}{unit}" if p else f"{n:.0f} {unit}"
        n /= 1024


def level(frac, warn=0.7, bad=0.9):
    return GREEN if frac < warn else AMBER if frac < bad else RED


def bar(d, x, y, w, h, frac, color):
    d.rounded_rectangle([x, y, x + w, y + h], radius=h // 2, fill=(40, 26, 70))
    if frac > 0:
        d.rounded_rectangle([x, y, x + max(h, int(w * min(frac, 1))), y + h], radius=h // 2, fill=color)


def metric(d, x, y, w, label, value, frac, color):
    d.text((x, y), label, font=F_SMALL, fill=DIM)
    d.text((x + w, y - 8), value, font=F_TXT, fill=TEXT, anchor="ra")
    bar(d, x, y + 58, w, 22, frac, color)


def render(s, svc, hist):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    M = 50

    # header
    d.text((M, 30), socket.gethostname().upper(), font=F_HUGE, fill=CYAN)
    d.text((W - M, 40), time.strftime("%H:%M"), font=F_HUGE, fill=TEXT, anchor="ra")
    up = int(s["uptime"])
    d.text((W - M, 210), f"{time.strftime('%d.%m.%Y')}   up {up // 86400}d {up % 86400 // 3600}h",
           font=F_SMALL, fill=DIM, anchor="ra")
    addrs = subprocess.run(["hostname", "-i"], capture_output=True, text=True).stdout.split()
    d.text((M + 8, 210), "  ".join(a for a in addrs if "." in a and not a.startswith("127.")) or "-",
           font=F_SMALL, fill=DIM)
    d.line([(M, 275), (W - M, 275)], fill=PINK, width=4)

    top = 315
    # column 1: system
    x, w = M, 900
    d.rounded_rectangle([x - 20, top - 20, x + w + 20, H - 40], radius=24, fill=PANEL)
    cpu = s["cpu"]
    d.text((x, top), "CPU", font=F_SMALL, fill=DIM)
    d.text((x, top + 40), f"{cpu:.0f}%", font=F_BIG, fill=level(cpu / 100))
    t = s["temp"]
    if t is not None:
        d.text((x + w, top + 40), f"{t:.0f}°C", font=F_BIG, fill=level(t, 55, 70), anchor="ra")
    d.text((x, top + 150), "load " + " ".join(s["load"]), font=F_SMALL, fill=DIM)
    # cpu history
    hx, hy, hw, hh = x, top + 205, w, 110
    d.rectangle([hx, hy, hx + hw, hy + hh], fill=(30, 18, 58))
    if len(hist) > 1:
        step = hw / (hist.maxlen - 1)
        off = hist.maxlen - len(hist)
        pts = [(hx + (off + i) * step, hy + hh - hh * v / 100) for i, v in enumerate(hist)]
        d.polygon(pts + [(pts[-1][0], hy + hh), (pts[0][0], hy + hh)], fill=(70, 30, 110))
        d.line(pts, fill=PINK, width=3)
    yy = top + 350
    used, tot = s["mem"]
    metric(d, x, yy, w, "RAM", f"{human(used * 1024)} / {human(tot * 1024)}", used / tot, level(used / tot))
    used, tot = s["swap"]
    if tot:
        metric(d, x, yy + 120, w, "SWAP (zram)", human(used * 1024), used / tot, level(used / tot, 0.3, 0.6))
    used, tot = s["disk"]
    metric(d, x, yy + 240, w, "DISK /", f"{human(used)} / {human(tot)}", used / tot, level(used / tot, 0.8, 0.9))

    # column 2: battery and network
    x, w = M + 980, 560
    d.rounded_rectangle([x - 20, top - 20, x + w + 20, H - 40], radius=24, fill=PANEL)
    b = s["bat"]
    d.text((x, top), "BATTERY", font=F_SMALL, fill=DIM)
    if b:
        col = GREEN if 20 <= b["cap"] <= 90 else AMBER if b["cap"] > 90 or b["cap"] >= 10 else RED
        d.text((x, top + 40), f"{b['cap']}%", font=F_HUGE, fill=col)
        bar(d, x, top + 220, w, 30, b["cap"] / 100, col)
        d.text((x, top + 275), f"{b['v']:.2f} V   {b['ma']:+.0f} mA", font=F_TXT, fill=TEXT)
        d.text((x, top + 335), f"{b['t']:.0f}°C", font=F_TXT, fill=level(b["t"], 38, 45))
    else:
        d.text((x, top + 40), "-", font=F_HUGE, fill=DIM)
    rx, tx = s["net"]
    d.text((x, top + 450), "NETWORK", font=F_SMALL, fill=DIM)
    d.text((x, top + 500), f"↓ {human(rx, 'B/s')}", font=F_TXT, fill=CYAN)
    d.text((x, top + 560), f"↑ {human(tx, 'B/s')}", font=F_TXT, fill=PINK)

    # column 3: services
    x, w = M + 1620, W - M - (M + 1620)
    d.rounded_rectangle([x - 20, top - 20, x + w + 20, H - 40], radius=24, fill=PANEL)
    d.text((x, top), "SERVICES", font=F_SMALL, fill=DIM)
    for i, (name, state) in enumerate(svc):
        y = top + 60 + i * 80
        col = GREEN if state == "active" else AMBER if state in ("activating", "reloading") else RED
        d.ellipse([x, y + 12, x + 32, y + 44], fill=col)
        d.text((x + 55, y), name.removesuffix(".service"), font=F_TXT, fill=TEXT if col == GREEN else col)
    return img


def to_fb(img):
    width, height = (int(v) for v in read(FB / "virtual_size").split(","))
    stride = int(read(FB / "stride"))
    img = img.rotate(90, expand=True)
    if img.size != (width, height):
        img = img.resize((width, height))
    raw = img.tobytes("raw", "BGRX")
    row = width * 4
    if stride != row:
        pad = b"\0" * (stride - row)
        raw = b"".join(raw[y * row:(y + 1) * row] + pad for y in range(height))
    return raw


def detach_console():
    for vt in Path("/sys/class/vtconsole").glob("vtcon*"):
        if "frame buffer" in (read(vt / "name") or ""):
            (vt / "bind").write_text("0")


def main(argv):
    sampler = Sampler()
    if argv[0] == "--png":
        time.sleep(1)
        render(sampler.sample(), services(argv[2:]), sampler.cpu_hist).save(argv[1])
        return
    brightness, names = argv[0], argv[1:]
    detach_console()
    Path(BACKLIGHT / "brightness").write_text(brightness)
    fd = os.open("/dev/fb0", os.O_WRONLY)
    while True:
        time.sleep(PERIOD - time.time() % PERIOD)
        os.pwrite(fd, to_fb(render(sampler.sample(), services(names), sampler.cpu_hist)), 0)


if __name__ == "__main__":
    main(sys.argv[1:])
