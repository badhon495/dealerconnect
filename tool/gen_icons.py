"""Generates the generic DealerConnect launcher icons (Android + web).

Dev-time helper (needs Pillow). A white paint drop on a teal tile: no real
brand marks. Run from the repo root: python3 tool/gen_icons.py
"""

import math

from PIL import Image, ImageDraw

TEAL = (18, 107, 132)
WHITE = (255, 255, 255)


def draw_icon(size, maskable=False, rounded=True):
    scale = 4  # draw large, downsample for smooth edges
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if maskable or not rounded:
        d.rectangle([0, 0, s, s], fill=TEAL)
    else:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=int(s * 0.22), fill=TEAL)
    # Maskable icons keep the art inside the central 80 % safe zone.
    k = 0.75 if maskable else 1.0
    cx, cy = s / 2, s / 2
    r = s * 0.19 * k
    body_cy = cy + s * 0.04 * k
    top = body_cy - s * 0.36 * k
    # Tangent points make the cone meet the circle without a kink.
    h = body_cy - top
    theta = math.acos(r / h)
    tx, ty = r * math.sin(theta), r * math.cos(theta)
    d.polygon([(cx, top), (cx - tx, body_cy - ty), (cx + tx, body_cy - ty)], fill=WHITE)
    d.ellipse([cx - r, body_cy - r, cx + r, body_cy + r], fill=WHITE)
    # A short "brush stroke" under the drop.
    bw, bh = s * 0.34 * k, s * 0.045 * k
    by = body_cy + r + s * 0.06 * k
    d.rounded_rectangle([cx - bw / 2, by, cx + bw / 2, by + bh], radius=bh / 2, fill=WHITE)
    return img.resize((size, size), Image.LANCZOS)


def main():
    android = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for density, px in android.items():
        draw_icon(px).save(f"android/app/src/main/res/mipmap-{density}/ic_launcher.png")
    draw_icon(192).save("web/icons/Icon-192.png")
    draw_icon(512).save("web/icons/Icon-512.png")
    draw_icon(192, maskable=True).save("web/icons/Icon-maskable-192.png")
    draw_icon(512, maskable=True).save("web/icons/Icon-maskable-512.png")
    draw_icon(32).save("web/favicon.png")
    draw_icon(512).save("docs/icon.png")
    print("icons written")


if __name__ == "__main__":
    main()
