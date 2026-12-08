"""Regenerates the QR Studio launcher icons.

Usage:
    python tools/generate_icons.py android/app/src/main/res
"""

import os
import random
import sys

from PIL import Image, ImageDraw

SEED = (103, 80, 164)  # Material seed violet

SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}


def draw_icon(size: int) -> Image.Image:
    s = size * 4  # supersample
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = int(s * 0.22)
    d.rounded_rectangle([0, 0, s - 1, s - 1], radius=r, fill=(*SEED, 255))

    overlay = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(overlay).rounded_rectangle(
        [0, 0, s - 1, s - 1], radius=r, fill=(255, 255, 255, 18)
    )
    img = Image.alpha_composite(img, overlay)
    d = ImageDraw.Draw(img)

    margin, module = int(s * 0.16), int(s * 0.048)

    def finder(x0: int, y0: int) -> None:
        d.rounded_rectangle([x0, y0, x0 + 7 * module, y0 + 7 * module], radius=int(module * 1.1), fill=(255, 255, 255, 255))
        d.rounded_rectangle([x0 + module, y0 + module, x0 + 6 * module, y0 + 6 * module], radius=int(module * 0.8), fill=(*SEED, 255))
        d.rounded_rectangle([x0 + 2 * module, y0 + 2 * module, x0 + 5 * module, y0 + 5 * module], radius=int(module * 0.5), fill=(255, 255, 255, 255))

    finder(margin, margin)
    finder(s - margin - 7 * module, margin)
    finder(margin, s - margin - 7 * module)

    random.seed(7)
    gx0, gy0 = margin + 9 * module, s - margin - 9 * module
    for i in range(5):
        for j in range(5):
            if i < 2 and j >= 3:
                continue
            if random.random() < 0.62:
                x, y = gx0 + i * module * 1.35, gy0 + j * module * 1.35
                if x + module < s - margin and y + module < s - margin:
                    d.rounded_rectangle([x, y, x + module, y + module], radius=int(module * 0.45), fill=(255, 255, 255, 255))

    return img.resize((size, size), Image.LANCZOS)


def main() -> None:
    res_dir = sys.argv[1] if len(sys.argv) > 1 else "android/app/src/main/res"
    for folder, px in SIZES.items():
        out = os.path.join(res_dir, folder)
        os.makedirs(out, exist_ok=True)
        draw_icon(px).save(os.path.join(out, "ic_launcher.png"))
        print(f"wrote {out}/ic_launcher.png ({px}px)")
    draw_icon(512).save(os.path.join(res_dir, "..", "..", "..", "..", "assets", "branding", "icon_512.png"))


if __name__ == "__main__":
    main()
