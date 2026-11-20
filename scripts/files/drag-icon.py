#!/usr/bin/env python3
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SCALE = 3


def palette():
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    with open(os.path.join(data, "theme-engine", "bare-colors.json")) as f:
        return json.load(f)


def rgba(value, alpha=255):
    h = value.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha)


def font(family, px):
    path = subprocess.run(
        ["fc-match", "-f", "%{file}", family],
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    return ImageFont.truetype(path, px)


def elide(name, limit):
    if len(name) <= limit:
        return name
    tail = (limit - 1) // 2
    return name[: limit - 1 - tail] + "…" + name[-tail:]


def folder(draw, x, y, s, c):
    draw.polygon(
        [
            (x, y + 0.12 * s),
            (x + 0.4 * s, y + 0.12 * s),
            (x + 0.5 * s, y + 0.22 * s),
            (x + s, y + 0.22 * s),
            (x + s, y + 0.88 * s),
            (x, y + 0.88 * s),
        ],
        fill=rgba(c["bgAlt"]),
        outline=rgba(c["accent"]),
        width=2 * SCALE,
    )
    draw.rectangle(
        [x + 2 * SCALE, y + 0.34 * s, x + s - 2 * SCALE, y + 0.88 * s - 2 * SCALE],
        fill=rgba(c["accent"], 70),
    )


def document(draw, x, y, s, c, ext, label):
    left, right, ear = x + 0.14 * s, x + 0.86 * s, 0.24 * s
    draw.polygon(
        [
            (left, y),
            (right - ear, y),
            (right, y + ear),
            (right, y + s),
            (left, y + s),
        ],
        fill=rgba(c["bgAlt"]),
        outline=rgba(c["accent"]),
        width=2 * SCALE,
    )
    draw.line(
        [(right - ear, y), (right - ear, y + ear), (right, y + ear)],
        fill=rgba(c["accent"]),
        width=2 * SCALE,
        joint="curve",
    )
    if ext:
        draw.text(
            ((left + right) / 2, y + 0.68 * s),
            ext,
            font=label,
            fill=rgba(c["accent"]),
            anchor="mm",
        )


def main():
    count, paths = int(sys.argv[1]), sys.argv[2:5]
    c = palette()
    size = int(c["size"])
    mono = c["mono"]
    name_font = font(mono, int(c["sizeSmall"]) * SCALE)
    ext_font = font(mono, round(size * 0.75) * SCALE)

    icon = round(size * 4) * SCALE
    step = round(size * 0.35) * SCALE
    layers = len(paths)
    margin = 8 * SCALE

    name = elide(os.path.basename(paths[0].rstrip("/")) or paths[0], 28)
    more = f" +{count - 1}" if count > 1 else ""
    pad_x, pad_y = round(size * 0.55) * SCALE, round(size * 0.3) * SCALE
    name_w = name_font.getlength(name)
    more_w = name_font.getlength(more)
    ascent, descent = name_font.getmetrics()
    chip_w = round(name_w + more_w) + 2 * pad_x
    chip_h = ascent + descent + 2 * pad_y

    stack_w = icon + step * (layers - 1)
    width = max(stack_w + 2 * margin, chip_w + 2 * SCALE)
    icon_h = icon + step * (layers - 1) + 2 * margin
    gap = round(size * 0.2) * SCALE - margin
    height = icon_h + gap + chip_h + 2 * SCALE

    art = Image.new("RGBA", (width, icon_h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(art)
    left = (width - stack_w) // 2
    for i in reversed(range(layers)):
        path = paths[i]
        x = left + step * i
        y = margin + step * (layers - 1 - i)
        if os.path.isdir(path):
            folder(draw, x, y + 0.12 * icon, icon, c)
        else:
            stem, dot, ext = os.path.basename(path).rpartition(".")
            ext = ext.upper()[:4] if dot and stem else ""
            document(draw, x, y, icon, c, ext, ext_font)

    alpha = art.getchannel("A")
    shadow = Image.new("RGBA", art.size, (0, 0, 0, 0))
    shadow.putalpha(alpha.point(lambda a: a * 90 // 255))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3 * SCALE))
    art.putalpha(alpha.point(lambda a: a * 215 // 255))

    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    out.alpha_composite(shadow, (0, 2 * SCALE))
    out.alpha_composite(art)

    chip = ImageDraw.Draw(out)
    cx = (width - chip_w) // 2
    cy = icon_h + gap
    chip.rectangle(
        [cx, cy, cx + chip_w - 1, cy + chip_h - 1],
        fill=rgba(c["bg"], 235),
        outline=rgba(c["border"]),
        width=SCALE,
    )
    chip.text((cx + pad_x, cy + pad_y), name, font=name_font, fill=rgba(c["fg"]))
    if more:
        chip.text(
            (cx + pad_x + name_w, cy + pad_y),
            more,
            font=name_font,
            fill=rgba(c["accent"]),
        )

    final = out.resize((width // SCALE, height // SCALE), Image.Resampling.LANCZOS)
    final.save(sys.stdout.buffer, "PNG")


if __name__ == "__main__":
    main()
