#!/usr/bin/python3
"""Puts a picture on the phone's screen, dimmed.

The picture is landscape; it is turned 90 degrees counterclockwise so that it
sits sideways on the portrait panel. The text console is detached from the
framebuffer first, so the login prompt and kernel messages do not draw over it.

    show-wallpaper.py PICTURE BRIGHTNESS
"""
import sys
from pathlib import Path

from PIL import Image

FB = Path("/sys/class/graphics/fb0")
BACKLIGHT = Path("/sys/class/backlight/backlight")


def main(picture: str, brightness: int) -> None:
    for vt in Path("/sys/class/vtconsole").glob("vtcon*"):
        if "frame buffer" in (vt / "name").read_text():
            (vt / "bind").write_text("0")

    width, height = (int(v) for v in (FB / "virtual_size").read_text().split(","))
    stride = int((FB / "stride").read_text())

    img = Image.open(picture).convert("RGB").rotate(90, expand=True)
    img = img.resize((width, height), Image.LANCZOS)
    # XRGB8888 in memory is B, G, R, X; rows are padded to the stride.
    raw = img.tobytes("raw", "BGRX")
    row = width * 4
    pad = b"\0" * (stride - row)
    with open("/dev/fb0", "wb") as fb:
        fb.write(b"".join(raw[y * row:(y + 1) * row] + pad for y in range(height)))

    (BACKLIGHT / "brightness").write_text(str(brightness))


if __name__ == "__main__":
    main(sys.argv[1], int(sys.argv[2]))
