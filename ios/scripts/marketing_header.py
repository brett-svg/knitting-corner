"""The App Store product-page header (App Store Connect → Product Page → Header and Search Results).

    build/asc-venv/bin/python scripts/marketing_header.py

Writes appstore/header/header-5244x2950.png and header-3840x1646.png. The page crops these
differently by device, so the icon, name and tagline sit in the middle and only decoration
reaches the edges.
"""
import math, pathlib
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "appstore/header"
ICON = ROOT / "KnitCorner/KnitCorner/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
SHOTS = ROOT / "appstore/screenshots"
TOP, BOTTOM = (40, 2, 98), (88, 30, 176)
RAINBOW = [(255, 140, 198), (255, 158, 138), (255, 243, 138), (140, 245, 181), (127, 229, 255)]


def face(path, size, variation):
    f = ImageFont.truetype(path, size)
    try:
        f.set_variation_by_name(variation)
    except Exception:
        pass
    return f


def gradient(w, h):
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return img


def strands(w, h):
    """Soft rainbow yarn strands sweeping across, like the stripes in the icon."""
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    thick = round(h * 0.035)
    for i, color in enumerate(RAINBOW):
        offset = (i - 2) * thick * 1.5
        points = []
        for k in range(0, 201):
            x = w * k / 200
            y = h * 0.62 + offset + math.sin(k / 200 * math.pi * 1.6 + 0.6) * h * 0.22
            points.append((x, y))
        d.line(points, fill=color + (150,), width=thick, joint="curve")
    return layer.filter(ImageFilter.GaussianBlur(thick * 0.15))


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius=radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def side_phone(name, height, angle):
    shot = Image.open(SHOTS / f"{name}.png").convert("RGB")
    # The designed screenshot already frames the phone; crop to just the phone area.
    box = (180, 700, shot.width - 180, shot.height - 60)
    phone = shot.crop(box)
    scale = height / phone.height
    phone = phone.resize((round(phone.width * scale), height), Image.LANCZOS)
    return rounded(phone, round(height * 0.05)).rotate(angle, expand=True, resample=Image.BICUBIC)


def render(w, h):
    img = gradient(w, h).convert("RGBA")
    img = Image.alpha_composite(img, strands(w, h))
    # Decorative phones near the edges (cropped away on narrow screens).
    # Taller images (16:9) push the phones further out so the tagline stays clear of them.
    spread = 0.36 if w / h < 2 else 0.34
    for name, cx, angle in (("stash", 0.5 - spread, 8), ("projects", 0.5 + spread, -8)):
        p = side_phone(name, round(h * 0.95), angle)
        img.alpha_composite(p, (round(w * cx - p.width / 2), round(h * 0.18)))
    # A soft dark pool behind the centered title so it reads over anything.
    pool = Image.new("L", (w, h), 0)
    ImageDraw.Draw(pool).ellipse((w * 0.27, h * 0.12, w * 0.73, h * 0.88), fill=170)
    pool = pool.filter(ImageFilter.GaussianBlur(h * 0.08))
    img = Image.composite(Image.new("RGBA", (w, h), TOP + (255,)), img, pool)

    d = ImageDraw.Draw(img)
    icon_size = round(h * 0.30)
    icon = rounded(Image.open(ICON).convert("RGB").resize((icon_size, icon_size), Image.LANCZOS),
                   round(icon_size * 0.225))
    img.alpha_composite(icon, ((w - icon_size) // 2, round(h * 0.16)))
    title = face("/System/Library/Fonts/NewYork.ttf", round(h * 0.14), "Bold")
    # Never wider than the middle 40%, which every crop keeps.
    tag = face("/System/Library/Fonts/SFNS.ttf", min(round(h * 0.045), round(w * 0.0165)), "Regular")
    ty = h * 0.16 + icon_size + h * 0.04
    d.text((w / 2, ty), "Purlfolio", font=title, fill="white", anchor="ma")
    d.text((w / 2, ty + h * 0.18), "Your yarn, patterns and projects in one place",
           font=tag, fill=(255, 255, 255, 225), anchor="ma")
    return img.convert("RGB")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for w, h in ((5244, 2950), (3840, 1646)):
        path = OUT / f"header-{w}x{h}.png"
        render(w, h).save(path, optimize=True)
        print(path.relative_to(ROOT))
