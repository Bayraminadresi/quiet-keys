"""Draws the Harf icon: a white keycap with a blue Ğ on the brand blue.
Writes adaptive-icon layers, legacy launcher PNGs and assets/icon.png.
Usage: python tool/make_icon.py"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
BLUE = (47, 111, 222, 255)
SHADE = (197, 210, 232, 255)
FONT = 'C:/Windows/Fonts/NotoSans-Bold.ttf'


def layer(size, mono=False, background=False):
    """One 108-dp adaptive layer at `size` px (keycap inside the 66-dp safe zone)."""
    s = size / 108
    img = Image.new('RGBA', (size, size), BLUE if background else (0, 0, 0, 0))
    if background:
        return img
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = 31 * s, 30 * s, 77 * s, 78 * s
    r = 9 * s
    white = (255, 255, 255, 255)
    if not mono:
        d.rounded_rectangle((x0, y0 + 3 * s, x1, y1), r, fill=SHADE)
    d.rounded_rectangle((x0, y0, x1, y1 - 3 * s), r, fill=white)
    font = ImageFont.truetype(FONT, int(36 * s))
    text = 'Ğ'
    bbox = d.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    cx, cy = (x0 + x1) / 2, (y0 + y1 - 3 * s) / 2
    color = (0, 0, 0, 0) if mono else BLUE
    if mono:
        # Monochrome: cut the letter out of the keycap.
        mask = Image.new('L', (size, size), 0)
        ImageDraw.Draw(mask).text((cx - tw / 2 - bbox[0], cy - th / 2 - bbox[1]), text, font=font, fill=255)
        img.putalpha(Image.eval(Image.merge('L', [img.getchannel('A')]), lambda a: a).point(lambda a: a))
        alpha = img.getchannel('A')
        alpha.paste(0, mask=mask)
        img.putalpha(alpha)
    else:
        d.text((cx - tw / 2 - bbox[0], cy - th / 2 - bbox[1]), text, font=font, fill=color)
    return img


def full(size):
    """Legacy square icon with rounded corners."""
    big = size * 4
    bg = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    m = Image.new('L', (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, big - 1, big - 1), big * 0.22, fill=255)
    bg.paste(Image.new('RGBA', (big, big), BLUE), mask=m)
    fg = layer(int(big * 108 / 72))
    off = (fg.width - big) // 2
    fg = fg.crop((off, off, off + big, off + big))
    bg.alpha_composite(fg)
    return bg.resize((size, size), Image.LANCZOS)


dens = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
for name, k in dens.items():
    d = os.path.join(RES, f'mipmap-{name}')
    os.makedirs(d, exist_ok=True)
    full(int(48 * k)).save(os.path.join(d, 'ic_launcher.png'))
    layer(int(108 * k)).save(os.path.join(d, 'ic_launcher_foreground.png'))
    layer(int(108 * k), mono=True).save(os.path.join(d, 'ic_launcher_monochrome.png'))

any_dir = os.path.join(RES, 'mipmap-anydpi-v26')
os.makedirs(any_dir, exist_ok=True)
with open(os.path.join(any_dir, 'ic_launcher.xml'), 'w', encoding='utf-8') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
''')
with open(os.path.join(RES, 'values', 'colors.xml'), 'w', encoding='utf-8') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#2F6FDE</color>
</resources>
''')
full(512).save(os.path.join(ROOT, 'assets', 'icon.png'))
full(256).save(os.path.join(ROOT, 'docs', 'icon.png'))
print('ok')
