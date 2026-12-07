#!/usr/bin/env python3
"""Referee voice clips from ffmpeg's flite speech synthesizer, deepened and
given hall echo. Needs ffmpeg built with flite, rubberband and aecho.

Usage: make_voice.py [output_dir]   (default app/assets/audio)
"""
import subprocess
import sys
from pathlib import Path

WORDS = {
    "ref_fight": "Fight!",
    "ref_knockout": "Knock out!",
    "ref_one": "One", "ref_two": "Two", "ref_three": "Three", "ref_four": "Four",
    "ref_five": "Five", "ref_six": "Six", "ref_seven": "Seven",
    "ref_eight": "Eight", "ref_nine": "Nine", "ref_ten": "Ten",
}


def make(out, name, text):
    af = ("rubberband=pitch=0.82,loudnorm=I=-14:TP=-1,"
          "aecho=0.7:0.5:70|140:0.3|0.15,volume=1.0")
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i",
         f"flite=text='{text}':voice=rms", "-af", af, "-ar", "32000", "-ac", "1",
         "-t", "1.6", "-c:a", "pcm_s16le", str(out / f"{name}.wav")],
        check=True)


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("app/assets/audio")
    out.mkdir(parents=True, exist_ok=True)
    for n, t in WORDS.items():
        make(out, n, t)
    print("wrote", len(WORDS), "voice clips")
