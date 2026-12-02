"""App Store screenshots with headlines, from the plain captures in screens/appstore/.

    build/asc-venv/bin/python scripts/marketing_screens.py

Writes appstore/screenshots/<name>.png at 1320 × 2868 (6.9-inch iPhone), the size the App Store
needs. Retake the plain captures first with `SIM="iPhone 18 Pro Max" scripts/screens.sh` (status bar
at 9:41) if the app's screens changed.
"""
import pathlib
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "screens/appstore"
OUT = ROOT / "appstore/screenshots"
W, H = 1320, 2868

# The app icon's colors.
TOP, BOTTOM = (46, 3, 112), (91, 33, 182)
RAINBOW = [(255, 140, 198), (255, 158, 138), (255, 243, 138), (140, 245, 181), (127, 229, 255)]

SLIDES = [
    ("home", "Pick up right where you left off",
     "What's on the needles and the gifts coming up, all on one screen."),
    ("stash", "Your whole stash at a glance",
     "Snap a yarn label and Purlfolio fills in the rest."),
    ("projects", "Plan it, knit it, finish it",
     "Track progress and the yarn set aside for each project."),
    ("patterns", "Patterns that know your stash",
     "See which yarn you already have for every pattern."),
    ("tools", "Needles, hooks and bins, sorted",
     "Know what you own, and print a label for every bin."),
]


def font(path, size, variation=None):
    f = ImageFont.truetype(path, size)
    if variation:
        try:
            f.set_variation_by_name(variation)
        except Exception:
            pass
    return f


HEADLINE = font("/System/Library/Fonts/NewYork.ttf", 112, "Bold")
SUBHEAD = font("/System/Library/Fonts/SFNS.ttf", 52, "Regular")


def balanced(draw, text, face, width):
    """Wrap into as few lines as fit, then even them out, so no word is left alone on a line."""
    lines = wrap(draw, text, face, width)
    best = lines
    trial_width = width
    while trial_width > width * 0.4:
        trial_width -= 10
        trial = wrap(draw, text, face, trial_width)
        if len(trial) > len(lines):
            break
        best = trial
    return best


def wrap(draw, text, face, width):
    lines, line = [], ""
    for word in text.split():
        trial = f"{line} {word}".strip()
        if draw.textlength(trial, font=face) <= width:
            line = trial
        else:
            lines.append(line)
            line = word
    lines.append(line)
    return lines


def background():
    img = Image.new("RGB", (W, H))
    px = img.load()
    for y in range(H):
        t = y / (H - 1)
        row = tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM))
        for x in range(W):
            px[x, y] = row
    # A soft glow behind the phone.
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse((W * 0.05, H * 0.30, W * 0.95, H * 0.95), fill=70)
    glow = glow.filter(ImageFilter.GaussianBlur(160))
    return Image.composite(Image.new("RGB", (W, H), (160, 110, 255)), img, glow)


def phone(screen, width):
    scale = width / screen.width
    shot = screen.resize((width, round(screen.height * scale)), Image.LANCZOS)
    radius = round(150 * scale)
    bezel = 22
    frame = Image.new("RGBA", (shot.width + bezel * 2, shot.height + bezel * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(frame)
    d.rounded_rectangle((0, 0, frame.width - 1, frame.height - 1), radius=radius + bezel, fill=(18, 12, 28, 255))
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, shot.width - 1, shot.height - 1), radius=radius, fill=255)
    frame.paste(shot, (bezel, bezel), mask)
    return frame


def slide(name, headline, subhead):
    img = background().convert("RGBA")
    d = ImageDraw.Draw(img)
    margin = 110
    y = 190
    for line in balanced(d, headline, HEADLINE, W - margin * 2):
        d.text((W / 2, y), line, font=HEADLINE, fill="white", anchor="ma")
        y += 132
    # Rainbow stripe, as on the icon.
    stripe_w, gap = 74, 14
    x0 = (W - (stripe_w * len(RAINBOW) + gap * (len(RAINBOW) - 1))) / 2
    for i, color in enumerate(RAINBOW):
        x = x0 + i * (stripe_w + gap)
        d.rounded_rectangle((x, y + 18, x + stripe_w, y + 30), radius=6, fill=color)
    y += 76
    for line in balanced(d, subhead, SUBHEAD, W - margin * 2 - 60):
        d.text((W / 2, y), line, font=SUBHEAD, fill=(255, 255, 255, 215), anchor="ma")
        y += 68

    device = phone(Image.open(SOURCE / f"{name}.png").convert("RGB"), 880)
    # The whole phone fits, with a little room below.
    top = min(y + 60, H - device.height - 60)
    # Shadow under the phone.
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        ((W - device.width) / 2 + 10, top + 40, (W + device.width) / 2 - 10, top + device.height + 40),
        radius=170, fill=(10, 0, 30, 150))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(50)))
    img.paste(device, ((W - device.width) // 2, top), device)
    return img.convert("RGB")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, headline, subhead in SLIDES:
        out = OUT / f"{name}.png"
        slide(name, headline, subhead).save(out, optimize=True)
        print(out.relative_to(ROOT))
