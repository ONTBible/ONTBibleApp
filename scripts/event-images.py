#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow"]
# ///
"""The two images of an App Store event, from the raw store screenshots.

    ./scripts/event-images.py

Writes `app/AppStore/evenement/carte.png` (1920×1080) and `detail.png`
(1080×1920): the cards of the Readings tab, the one being read in front. No
text in the image, and the lower third stays quiet: Apple writes the title
there. `captures.sh` must have run before (`app/Captures/brut/`).
"""

import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SCREENSHOT = ROOT / "app/Captures/brut/iphone-6.9/04.png"
OUTPUT = ROOT / "app/AppStore/evenement"

GLOW = (0x45, 0x18, 0x26)
NIGHT = (0x08, 0x03, 0x05)

# Where each card sits in the 1320×2868 screenshot: left, top, right, bottom.
# The third stops above the bar that covers its end.
READING = (50, 691, 642, 1515)
RIGHT = (680, 693, 1270, 1513)
LEFT = (50, 1645, 640, 2412)
CORNER = 66
OVERSAMPLING = 3


def rounded(size, radius):
    large = (size[0] * OVERSAMPLING, size[1] * OVERSAMPLING)
    mask = Image.new("L", large, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, large[0] - 1, large[1] - 1), radius=radius * OVERSAMPLING, fill=255
    )
    return mask.resize(size, Image.LANCZOS)


def card(screen, box, scale, angle, dimmed):
    piece = screen.crop(box)
    size = (round(piece.width * scale), round(piece.height * scale))
    piece = piece.resize(size, Image.LANCZOS)
    if dimmed:
        piece = Image.blend(piece, Image.new("RGB", size, NIGHT), dimmed)
    # The screenshot is nearly black around the cards: lift them off the ground.
    piece = ImageChops.add(piece, Image.new("RGB", size, (14, 7, 9)))
    piece.putalpha(rounded(size, round(CORNER * scale)))
    return piece.rotate(angle, Image.BICUBIC, expand=True)


def ground(size):
    width, height = size
    light = Image.new("L", (width // 8, height // 8), 0)
    w, h = light.size
    ImageDraw.Draw(light).ellipse((w * 0.12, -h * 0.05, w * 0.88, h * 0.8), fill=255)
    light = light.filter(ImageFilter.GaussianBlur(min(w, h) * 0.22)).resize(size, Image.BICUBIC)
    return Image.composite(Image.new("RGB", size, GLOW), Image.new("RGB", size, NIGHT), light)


def place(canvas, piece, center):
    corner = (round(center[0] - piece.width / 2), round(center[1] - piece.height / 2))
    alpha = Image.new("L", canvas.size, 0)
    alpha.paste(piece.getchannel("A"), (corner[0], corner[1] + 26))
    shadow = alpha.filter(ImageFilter.GaussianBlur(38)).point(lambda a: round(a * 0.75))
    canvas.paste(Image.new("RGB", canvas.size, (0, 0, 0)), (0, 0), shadow)
    canvas.paste(piece, corner, piece)


def compose(screen, size, scale, spread, drop, middle):
    canvas = ground(size)
    x, y = size[0] / 2, size[1] * middle
    place(canvas, card(screen, LEFT, scale * 0.9, 9, 0.25), (x - spread, y + drop))
    place(canvas, card(screen, RIGHT, scale * 0.9, -9, 0.25), (x + spread, y + drop))
    place(canvas, card(screen, READING, scale, 0, 0), (x, y))
    return canvas


def main():
    if not SCREENSHOT.exists():
        sys.exit(f"{SCREENSHOT} is missing: run scripts/captures.sh first")
    screen = Image.open(SCREENSHOT).convert("RGB")
    if screen.size != (1320, 2868):
        sys.exit(f"{SCREENSHOT} is {screen.size}, not 1320×2868: the card positions no longer hold")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    compose(screen, (1920, 1080), 0.86, 470, 24, 0.43).save(OUTPUT / "carte.png")
    # Tall image: the two behind rise, or the one in front hides their numbers.
    compose(screen, (1080, 1920), 0.92, 255, -330, 0.46).save(OUTPUT / "detail.png")


if __name__ == "__main__":
    main()
