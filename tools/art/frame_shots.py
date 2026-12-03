#!/usr/bin/env python3
"""Frames raw phone screenshots into store images (navy panel, caption, rounded shot).

Usage: frame_shots.py <raw_dir> <out_dir> <captions.json>
captions.json maps a file name (without .png) to its caption, in the order to show:
  {"fight": "Tap to punch, hold to block", "home": "Come back every day"}
Portrait shots become 1080x1920, landscape shots 1920x1080 (Play and App Store accept both).
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
NAVY = "#14213D"


def font(size: int) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(ROOT / "app/assets/fonts/Inter.ttf"), size)
    try:
        f.set_variation_by_name("Bold")
    except Exception:
        pass
    return f


def wrap(draw: ImageDraw.ImageDraw, text: str, fnt, width: int):
    lines, line = [], ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if draw.textlength(trial, font=fnt) <= width:
            line = trial
        else:
            lines.append(line)
            line = word
    lines.append(line)
    return lines


def frame(src: Path, caption: str, out: Path) -> None:
    shot = Image.open(src).convert("RGB")
    portrait = shot.height >= shot.width
    w, h = (1080, 1920) if portrait else (1920, 1080)
    canvas = Image.new("RGB", (w, h), NAVY)
    d = ImageDraw.Draw(canvas)
    fnt = font(74 if portrait else 64)
    lines = wrap(d, caption, fnt, w - 160)
    y = 70
    for line in lines:
        d.text(((w - d.textlength(line, font=fnt)) / 2, y), line, font=fnt, fill="#FFE08A")
        y += int(fnt.size * 1.2)
    top = y + 40
    box_w, box_h = w - 160, h - top - 70
    scale = min(box_w / shot.width, box_h / shot.height)
    size = (int(shot.width * scale), int(shot.height * scale))
    shot = shot.resize(size, Image.LANCZOS)
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0], size[1]), radius=48, fill=255)
    canvas.paste(shot, ((w - size[0]) // 2, top + (box_h - size[1]) // 2), mask)
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out)


if __name__ == "__main__":
    raw, out, caps = Path(sys.argv[1]), Path(sys.argv[2]), json.loads(Path(sys.argv[3]).read_text())
    for i, (name, caption) in enumerate(caps.items(), 1):
        frame(raw / f"{name}.png", caption, out / f"{i:02d}_{name}.png")
    print(f"{len(caps)} store images in {out}")
