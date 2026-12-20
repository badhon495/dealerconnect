"""Generates docs/qr-sheet.png: printable QR codes for five demo SKUs.

Dev-time helper only (needs `pip install qrcode pillow`); the app itself has no
QR-rendering dependency. Payloads equal the SKU, matching the seed's ZZQR field.
Run from the repo root: python3 tool/gen_qr_sheet.py
"""

import qrcode
from PIL import Image, ImageDraw, ImageFont

PRODUCTS = [
    ("DC-EXT-004", "MonsoonShield Exterior Emulsion 4L"),
    ("DC-EXT-020", "MonsoonShield Exterior Emulsion 20L"),
    ("DC-INT-004", "SilkWeave Interior Emulsion 4L"),
    ("DC-PRI-004", "WallPrime Alkali-Resistant Primer 4L"),
    ("DC-DST-020", "FreshWall Acrylic Distemper 20KG"),
]

CELL_W, CELL_H, QR = 420, 470, 340


def font(size):
    for path in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/TTF/DejaVuSans.ttf",
    ):
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            pass
    return ImageFont.load_default()


def main():
    cols, rows = 3, 2
    sheet = Image.new("RGB", (cols * CELL_W, rows * CELL_H + 60), "white")
    draw = ImageDraw.Draw(sheet)
    draw.text((20, 18), "DealerConnect demo - scan from New order > Scan", fill="black", font=font(26))
    for i, (sku, name) in enumerate(PRODUCTS):
        x, y = (i % cols) * CELL_W, (i // cols) * CELL_H + 60
        img = qrcode.make(sku, box_size=10, border=2).resize((QR, QR)).convert("RGB")
        sheet.paste(img, (x + (CELL_W - QR) // 2, y + 10))
        draw.text((x + 40, y + QR + 20), sku, fill="black", font=font(26))
        draw.text((x + 40, y + QR + 56), name, fill="black", font=font(16))
    sheet.save("docs/qr-sheet.png")
    print("wrote docs/qr-sheet.png")


if __name__ == "__main__":
    main()
