#!/usr/bin/env python3
"""Draws the app icon, splash, store graphics and website images from one SVG.

Run from the repo root: python3 tools/art/make_art.py
Needs rsvg-convert and Pillow. Output is deterministic. All art is original.
"""
import json
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
TPL = (Path(__file__).parent / "glove.svg.tpl").read_text()
NAVY = "#0B1B45"
BURST = '<rect width="1024" height="1024" rx="@RX@" fill="url(#bg)"/><path d="M512 520 L1412 520 L1398 678Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L1343 864 L1270 1005Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L1148 1156 L1027 1258Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L856 1351 L705 1399Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L512 1420 L354 1406Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L168 1351 L27 1278Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L-124 1156 L-226 1035Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L-319 864 L-367 713Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L-388 520 L-374 362Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L-319 176 L-246 35Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L-124 -116 L-3 -218Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L168 -311 L319 -359Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L512 -380 L670 -366Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L856 -311 L997 -238Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L1148 -116 L1250 5Z" fill="#FFD36B" opacity="0.16"/><path d="M512 520 L1343 176 L1391 327Z" fill="#FFD36B" opacity="0.16"/>'
RES = ROOT / "app/android/app/src/main/res"
IOS = ROOT / "app/ios/Runner/Assets.xcassets"


def svg(scale: float, background: bool, rounded: int = 0, only_background: bool = False) -> str:
    body = TPL.replace("@SCALE@", str(scale))
    body = body.replace("@BACKGROUND@", BURST.replace("@RX@", str(rounded)) if background or only_background else "")
    if only_background:
        body = body.split("<g transform")[0] + "</svg>"
    return body


def render(text: str, size: int, out: Path, flatten: bool = False) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_suffix(".svg")
    tmp.write_text(text)
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), str(tmp), "-o", str(out)], check=True)
    tmp.unlink()
    if flatten:  # the App Store icon must have no transparency
        img = Image.open(out).convert("RGBA")
        base = Image.new("RGB", img.size, NAVY)
        base.paste(img, mask=img.split()[3])
        base.save(out)


def android() -> None:
    sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for d, px in sizes.items():
        render(svg(1.0, True, 200), px, RES / f"mipmap-{d}/ic_launcher.png")
    # adaptive icon: the glove stays inside the 66% safe zone
    fg = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for d, px in fg.items():
        render(svg(0.8, False), px, RES / f"mipmap-{d}/ic_launcher_foreground.png")
    for d, px in fg.items():
        render(svg(1.0, False, 0, True), px, RES / f"mipmap-{d}/ic_launcher_background.png")
    (RES / "mipmap-anydpi-v26").mkdir(parents=True, exist_ok=True)
    (RES / "mipmap-anydpi-v26/ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '</adaptive-icon>\n')
    (RES / "values/ic_launcher_background.xml").write_text(
        f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">{NAVY}</color>\n</resources>\n')
    render(svg(1.05, False), 288, RES / "drawable-nodpi/splash_logo.png")
    for name in ("drawable", "drawable-v21"):
        (RES / name / "launch_background.xml").write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
            f'    <item android:drawable="@color/ic_launcher_background" />\n'
            '    <item>\n        <bitmap android:gravity="center" android:src="@drawable/splash_logo" />\n    </item>\n'
            '</layer-list>\n')


def ios() -> None:
    icons = IOS / "AppIcon.appiconset"
    for img in json.loads((icons / "Contents.json").read_text())["images"]:
        px = round(float(img["size"].split("x")[0]) * int(img["scale"].rstrip("x")))
        render(svg(1.0, True), px, icons / img["filename"], flatten=True)
    launch = IOS / "LaunchImage.imageset"
    for name, px in (("LaunchImage.png", 168), ("LaunchImage@2x.png", 336), ("LaunchImage@3x.png", 504)):
        render(svg(0.8, False), px, launch / name)
    sb = ROOT / "app/ios/Runner/Base.lproj/LaunchScreen.storyboard"
    text = sb.read_text()
    navy = '<color key="backgroundColor" red="0.0784" green="0.1294" blue="0.2392" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>'
    import re
    text = re.sub(r'<color key="backgroundColor" red="1" green="1" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>', navy, text)
    sb.write_text(text)


def font(size: int) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(ROOT / "app/assets/fonts/Inter.ttf"), size)
    try:
        f.set_variation_by_name("Bold")
    except Exception:
        pass
    return f


def caption(img: Image.Image, x: int, y: int, title: int, sub: int) -> None:
    d = ImageDraw.Draw(img)
    d.text((x, y), "Gevurah", font=font(title), fill="#FFE08A")
    d.text((x, y + title * 1.15), "Boxing", font=font(title), fill="#FFFFFF")
    d.text((x, y + title * 2.5), "Faith Fight Game", font=font(sub), fill="#C9D3EA")


def store_and_web() -> None:
    store = ROOT / "store"
    render(svg(1.0, True), 512, store / "play_icon_512.png", flatten=True)
    # feature graphic 1024x500: glove left, name right
    glove = ROOT / "store/_glove.png"
    render(svg(0.95, False), 440, glove)
    banner = Image.new("RGB", (1024, 500), NAVY)
    g = Image.open(glove).convert("RGBA")
    banner.paste(g, (60, 30), g)
    glove.unlink()
    caption(banner, 520, 120, 96, 40)
    banner.save(store / "feature_graphic_1024x500.png")
    web = ROOT / "website"
    render(svg(1.0, True, 200), 512, web / "icon-512.png")
    render(svg(1.0, True, 200), 180, web / "apple-touch-icon.png", flatten=True)
    render(svg(1.0, True, 200), 32, web / "favicon-32.png")
    og = Image.new("RGB", (1200, 630), NAVY)
    gl = ROOT / "website/_g.png"
    render(svg(0.95, False), 520, gl)
    g = Image.open(gl).convert("RGBA")
    og.paste(g, (80, 55), g)
    gl.unlink()
    caption(og, 640, 150, 118, 48)
    og.save(web / "og-image.png")


if __name__ == "__main__":
    android()
    ios()
    store_and_web()
    print("art written")
