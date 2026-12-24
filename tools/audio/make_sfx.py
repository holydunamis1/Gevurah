#!/usr/bin/env python3
"""Synthesizes the game's sound effects and fight music. Original sounds, no
licensing, and a fixed seed so the same script always writes the same bytes.

Effects are layered (body thump + noise slap + click, formant voices, inharmonic
metal for the bell) rather than bare tones, so they sound like contact, not
beeps. Referee voices come from make_voice.py (a speech synthesizer).

Usage: make_sfx.py [output_dir]   (default app/assets/audio)
"""
import sys
import wave
from pathlib import Path

import numpy as np
from scipy import signal

RATE = 32000
MUSIC_RATE = 22050
SEED = 20261207


# ---------------------------------------------------------------- basics
def t_axis(ms, rate=RATE):
    return np.arange(int(rate * ms / 1000)) / rate


def env(n, attack_ms=2.0, decay=8.0, rate=RATE):
    t = np.arange(n) / n
    a = np.minimum(1.0, np.arange(n) / max(1.0, rate * attack_ms / 1000))
    return a * np.exp(-decay * t)


def sine(freq, ms, end_freq=None, rate=RATE):
    t = t_axis(ms, rate)
    f = freq if end_freq is None else np.linspace(freq, end_freq, len(t))
    return np.sin(2 * np.pi * np.cumsum(np.broadcast_to(f, t.shape)) / rate)


def noise(rng, ms, rate=RATE):
    return rng.uniform(-1, 1, int(rate * ms / 1000))


def lowpass(x, hz, order=3, rate=RATE):
    return signal.sosfilt(signal.butter(order, hz, "low", fs=rate, output="sos"), x)


def highpass(x, hz, order=3, rate=RATE):
    return signal.sosfilt(signal.butter(order, hz, "high", fs=rate, output="sos"), x)


def bandpass(x, lo, hi, order=2, rate=RATE):
    return signal.sosfilt(signal.butter(order, [lo, hi], "band", fs=rate, output="sos"), x)


def resonator(x, hz, q, rate=RATE):
    b, a = signal.iirpeak(hz, q, fs=rate)
    return signal.lfilter(b, a, x)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def later(x, ms, rate=RATE):
    return np.concatenate([np.zeros(int(rate * ms / 1000)), x])


def reverb(x, rng, decay_ms=350, wet=0.3, rate=RATE):
    """A small hall: a few decaying echoes smoothed together."""
    n = int(rate * decay_ms / 1000)
    ir = rng.normal(0, 1, n) * np.exp(-6 * np.arange(n) / n)
    ir = lowpass(ir, 3500, 1, rate)
    ir /= np.abs(ir).sum() + 1e-9
    wetsig = signal.fftconvolve(x, ir)[: len(x) + n]
    out = np.zeros(len(wetsig))
    out[: len(x)] += x
    return out + wet * wetsig * 6


def formant_voice(rng, f0_start, f0_end, ms, formants, vib=0.0, breath=0.12, rate=RATE):
    """A sung/shouted vowel: a harmonic-rich source through formant filters."""
    n = int(rate * ms / 1000)
    f0 = np.linspace(f0_start, f0_end, n) * (1 + vib * np.sin(2 * np.pi * 5.5 * np.arange(n) / rate))
    ph = 2 * np.pi * np.cumsum(f0) / rate
    src = sum(np.sin(ph * k) / k for k in range(1, 24))
    src = src + breath * rng.uniform(-1, 1, n) * 6
    out = np.zeros(n)
    for hz, q, g in formants:
        out += g * resonator(src, hz, q, rate)
    return out


# ---------------------------------------------------------------- effects
def thump(rng, f0=110, f1=48, ms=240, bright=2600, slap=0.8, boom=1.0):
    """Contact: low body thump + noise slap + a tiny click."""
    n = int(RATE * ms / 1000)
    body = boom * sine(f0, ms, f1) * env(n, 1.0, 7)
    sl = slap * lowpass(noise(rng, ms), bright) * env(n, 0.5, 22)
    click = 0.5 * highpass(noise(rng, 12), 2500) * env(int(RATE * 0.012), 0.2, 6)
    return mix(body, sl, click)


def crack(rng, ms=90, lo=900, hi=4500, pop=300, g=1.0):
    """The mid-range 'smack' of a glove landing. Phone speakers play almost nothing below 150 Hz,
    so the contact has to live at 300 Hz to 4 kHz to be heard at all."""
    n = int(RATE * ms / 1000)
    snap = bandpass(noise(rng, ms), lo, hi) * env(n, 0.3, 14)
    body = sine(pop, ms, pop * 0.6) * env(n, 0.5, 9)
    return g * mix(snap * 1.3, body * 0.8)


def whoosh(rng, ms=160, lo=500, hi=3200, peak=0.45):
    n = int(RATE * ms / 1000)
    x = bandpass(noise(rng, ms), lo, hi)
    shape = np.sin(np.pi * (np.arange(n) / n) ** peak) ** 2
    return x * shape


def metal(freq, ms, decay=4.0, partials=(1.0, 2.0, 2.76, 5.4, 8.93), amps=(1.0, 0.55, 0.7, 0.4, 0.25)):
    n = int(RATE * ms / 1000)
    t = np.arange(n) / RATE
    out = sum(a * np.sin(2 * np.pi * freq * p * t) * np.exp(-decay * (1 + 0.35 * i) * np.arange(n) / n) for i, (p, a) in enumerate(zip(partials, amps)))
    return out


def brass(freq, ms, vol=1.0, glide=None):
    n = int(RATE * ms / 1000)
    f = freq if glide is None else np.linspace(freq, glide, n)
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(f, (n,))) / RATE
    x = sum(np.sin(ph * k) / (k ** 0.8) for k in range(1, 14))
    swell = np.minimum(1, np.arange(n) / (RATE * 0.06)) * np.exp(-2.5 * np.arange(n) / n)
    return vol * lowpass(x, 3200, 2) * swell


def pluck(freq, ms, vol=1.0, rate=RATE, cutoff=2400):
    n = int(rate * ms / 1000)
    t = np.arange(n) / rate
    x = sum(np.sin(2 * np.pi * freq * k * t) / k for k in range(1, 12))
    return vol * lowpass(x, cutoff, 2, rate) * np.exp(-5 * np.arange(n) / n)


def crowd_noise(rng, ms, swell=True, level=1.0):
    n = int(RATE * ms / 1000)
    base = lowpass(highpass(noise(rng, ms), 250), 3200)
    x = base
    if swell:
        x = x * np.sin(np.pi * (np.arange(n) / n) ** 0.8) ** 1.5
    return level * x


def drum(rng, f0=150, f1=60, ms=200, decay=8.0, grit=0.25, bright=900):
    """A skin drum: a short pitch drop with a soft noise 'slap', no ringing tone."""
    n = int(RATE * ms / 1000)
    body = sine(f0, ms, f1) * env(n, 1.5, decay)
    slap = grit * lowpass(noise(rng, ms), bright) * env(n, 0.5, decay * 2.5)
    return body + slap


def tick(rng, hz=1200, ms=60, q=6.0):
    """A dry wooden tick: a tiny burst of noise through one resonance."""
    n = int(RATE * ms / 1000)
    x = resonator(noise(rng, ms), hz, q) * env(n, 0.2, 14)
    return x / (np.abs(x).max() + 1e-9)


def applause(rng, ms, density=260.0, level=1.0):
    """Many small hand-claps at random moments over a soft bed of room noise."""
    n = int(RATE * ms / 1000)
    out = np.zeros(n)
    for _ in range(int(density * ms / 1000)):
        o = int(rng.uniform(0, n - 400))
        hz = rng.uniform(1200, 3000)
        c = resonator(noise(rng, 12), hz, 2.5) * env(int(RATE * 0.012), 0.1, 7) * rng.uniform(0.3, 1.0)
        out[o : o + len(c)] += c[: n - o]
    bed = lowpass(highpass(noise(rng, ms), 400), 2600) * 0.25
    swell = np.sin(np.pi * (np.arange(n) / n) ** 0.8) ** 1.3
    return level * (out / (np.abs(out).max() + 1e-9) * 0.9 + bed) * swell


def breath(rng, ms=240, lo=500, hi=2200):
    """A breath out: shaped noise, no pitch."""
    n = int(RATE * ms / 1000)
    return bandpass(noise(rng, ms), lo, hi) * env(n, 12, 4.5)


def pad_chord(freqs, ms, vol=1.0, cutoff=1100, rate=RATE):
    """A warm, slow pad: a few slightly detuned saws, low-passed, with a long attack and release."""
    n = int(rate * ms / 1000)
    t = np.arange(n) / rate
    x = np.zeros(n)
    for f in freqs:
        for det in (-0.004, 0.0, 0.004):
            x += signal.sawtooth(2 * np.pi * f * (1 + det) * t) / (3 * len(freqs))
    shape = np.sin(np.pi * np.minimum(1.0, t / (ms / 1000))) ** 1.5
    return vol * lowpass(x, cutoff, 2, rate) * shape


def build(rng):
    s = {}
    # opponent tells (they must be easy to read as warnings): a rising whoosh and a drum, no beeps
    s["tell"] = mix(whoosh(rng, 170, 700, 3800, 1.6) * 0.8, drum(rng, 190, 120, 170, 9, 0.2) * 0.7)
    s["tell_heavy"] = mix(drum(rng, 95, 42, 400, 4.5, 0.3, 700) * 1.0, whoosh(rng, 380, 200, 1800, 1.8) * 0.8)
    s["tell_flurry"] = np.concatenate([mix(tick(rng, 1100 + 120 * k, 70, 7) * 0.9, np.zeros(int(RATE * 0.1))) for k in range(3)])
    # your punches
    s["punch"] = mix(whoosh(rng, 120, 800, 3600, 1.2) * 0.7, later(mix(thump(rng, 150, 70, 110, 1800, 0.6, 0.5), crack(rng, 70, 1000, 4200, 320, 0.9)), 45))
    for i, (f0, bright) in enumerate(((115, 2600), (135, 3000), (100, 2200))):
        name = "hit" if i == 0 else f"hit{i + 1}"
        s[name] = mix(thump(rng, f0, 50, 230, bright, 0.9, 0.25), crack(rng, 110, 800 + 100 * i, 4600, 260 + 40 * i, 2.4))
    s["hit_taken"] = mix(crack(rng, 150, 600, 4000, 220, 2.6), thump(rng, 90, 36, 380, 1800, 0.9, 0.35), sine(60, 420, 30) * env(int(RATE * 0.42), 2, 5) * 0.25)
    s["grunt"] = mix(breath(rng, 260, 350, 1500) * 0.8, drum(rng, 110, 70, 200, 8, 0.1) * 0.5)
    s["guard"] = mix(crack(rng, 80, 1200, 5000, 420, 0.9), thump(rng, 200, 120, 130, 1500, 0.5, 0.5), later(bandpass(noise(rng, 60), 900, 2600) * env(int(RATE * 0.06), 0.2, 14) * 0.5, 4))
    s["guard_up"] = mix(bandpass(noise(rng, 170), 1500, 4200) * env(int(RATE * 0.17), 10, 6) * 0.8, drum(rng, 240, 150, 120, 10, 0.2) * 0.5)
    s["slip"] = whoosh(rng, 220, 300, 2200, 0.9) * 0.8
    # a clean block: a soft double tap and a short glassy ring
    ring = sum(sine(f, 520) * env(int(RATE * 0.52), 2, 7) * a for f, a in ((988, 0.5), (1480, 0.3), (1976, 0.15)))
    s["perfect"] = reverb(mix(drum(rng, 260, 160, 90, 10, 0.3) * 0.6, later(ring * 0.55, 30)), rng, 250, 0.2)
    # knockdown and counting
    fall = mix(thump(rng, 80, 32, 480, 900, 0.7, 1.5), later(lowpass(noise(rng, 320), 700) * env(int(RATE * 0.32), 1, 7) * 0.7, 120), later(thump(rng, 70, 30, 360, 700, 0.5, 1.0), 260))
    rope = later(sum(resonator(noise(rng, 260), hz, 30) * env(int(RATE * 0.26), 3, 5) * 0.05 for hz in (900, 1400, 2100)), 60)
    s["down"] = mix(fall, rope[: len(fall)])
    s["count"] = mix(thump(rng, 320, 220, 110, 1200, 0.4, 0.9) * 0.9, bandpass(noise(rng, 30), 1500, 4500) * env(int(RATE * 0.03), 0.2, 8) * 0.5)
    # the bell: three quick dings
    ding = metal(760, 1200, 3.2) * 0.8
    bell = np.zeros(int(RATE * 2.0))
    for k in range(3):
        o = int(RATE * 0.17 * k)
        bell[o : o + len(ding)] += ding[: len(bell) - o]
    s["bell"] = reverb(bell, rng, 400, 0.15)
    # jingles: drums and a warm chord, no fanfare
    win = mix(
        applause(rng, 1500, 220, 0.9),
        later(drum(rng, 140, 55, 420, 6, 0.3) * 0.9, 0),
        later(drum(rng, 140, 55, 420, 6, 0.3) * 0.9, 200),
        later(pad_chord((261.6, 329.6, 392.0, 523.3), 1500, 0.7, 1800), 150),
    )
    s["win"] = reverb(win, rng, 450, 0.2)
    lose = mix(
        later(drum(rng, 120, 40, 700, 4, 0.2, 600), 0),
        later(pad_chord((196.0, 233.1, 293.7), 1700, 0.6, 700), 80),
    )
    s["lose"] = reverb(lose, rng, 350, 0.2)
    # a struggle defeated: it lifts and dissolves: a rising airy sweep over a low boom
    lift = highpass(noise(rng, 1300), 800) * np.sin(np.pi * np.linspace(0, 1, int(RATE * 1.3)) ** 0.7) ** 2 * np.linspace(0.2, 1.0, int(RATE * 1.3))
    s["defeat"] = reverb(mix(lift * 0.6, drum(rng, 90, 36, 800, 3.5, 0.15, 500) * 0.9), rng, 400, 0.25)
    sw = whoosh(rng, 380, 200, 4200, 2.4)
    sw = sw * np.linspace(0.2, 1.0, len(sw))
    s["super"] = mix(sw, later(thump(rng, 120, 38, 520, 2000, 1.0, 1.6), 380), later(highpass(noise(rng, 500), 1500) * env(int(RATE * 0.5), 2, 5) * 0.4, 380))
    # the crowd: noise and hands only, no voices
    s["crowd"] = crowd_noise(rng, 1400, True, 0.9)
    s["cheer"] = reverb(applause(rng, 2800, 320, 1.0), rng, 300, 0.15)
    gasp_n = int(RATE * 0.6)
    s["gasp"] = bandpass(noise(rng, 600), 600, 2800) * np.sin(np.pi * (np.arange(gasp_n) / gasp_n) ** 0.7) ** 2 * 0.8
    s["music"] = music(rng)
    return s


# ---------------------------------------------------------------- music
def music(rng):
    """A tense, steady 8-bar loop at 100 BPM in A minor: soft skin drums, a shaker, a low
    sub note and a slow warm pad. No melody and no pitched lead, so it never 'sings' over the fight.
    Mono, 22.05 kHz to stay small. Every bar starts and ends silent in the pad, so it loops cleanly."""
    r = MUSIC_RATE
    bpm = 100
    beat = 60.0 / bpm
    bars = 8
    total = int(r * beat * 4 * bars)
    out = np.zeros(total + r)

    def put(start_beat, x):
        o = int(r * beat * start_beat)
        end = min(len(out), o + len(x))
        if end > o:
            out[o:end] += x[: end - o]

    def kick(g):
        n = int(r * 0.22)
        body = np.sin(2 * np.pi * np.cumsum(np.linspace(190, 70, n)) / r) * np.exp(-9 * np.arange(n) / n)
        click = lowpass(rng.uniform(-1, 1, n), 3000, 2, r) * np.exp(-60 * np.arange(n) / n) * 0.5
        return g * (body + click)

    def snare(g):
        n = int(r * 0.2)
        body = np.sin(2 * np.pi * 210 * np.arange(n) / r) * np.exp(-16 * np.arange(n) / n)
        crack = bandpass(rng.uniform(-1, 1, n), 1400, 5200, 2, r) * np.exp(-11 * np.arange(n) / n)
        return g * (0.5 * body + 0.9 * crack)

    def hat(g):
        n = int(r * 0.05)
        return g * bandpass(rng.uniform(-1, 1, n), 5500, 10000, 2, r) * np.exp(-18 * np.arange(n) / n)

    def bass(f, beats, g):
        n = int(r * beat * beats)
        t = np.arange(n) / r
        x = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * 2 * f * t) + 0.25 * np.sin(2 * np.pi * 3 * f * t)) * np.exp(-5 * t / (beat * beats))
        return g * x * np.minimum(1.0, np.arange(n) / (r * 0.008))

    chords = [(220.0, 261.6, 329.6), (174.6, 220.0, 261.6), (196.0, 246.9, 293.7), (220.0, 261.6, 329.6)]  # Am F G Am
    roots = [110.0, 87.3, 98.0, 110.0]  # bass sits at 90-110 Hz plus its overtones, so a phone speaker still plays it
    for bar in range(bars):
        b0 = bar * 4
        ci = bar % 4
        put(b0, kick(1.0))  # a plain backbeat: kick on 1 and 3, snare on 2 and 4
        put(b0 + 2, kick(0.9))
        if bar % 2 == 1:
            put(b0 + 3.5, kick(0.6))
        put(b0 + 1, snare(0.9))
        put(b0 + 3, snare(1.0))
        for e in range(8):
            put(b0 + e * 0.5, hat(0.45 if e % 2 else 0.7))
        put(b0, bass(roots[ci], 1.5, 0.5))
        put(b0 + 2, bass(roots[ci], 1.0, 0.4))
        put(b0 + 3, bass(roots[ci] * 1.5, 0.75, 0.3))
        put(b0, pad_chord_music(chords[ci], beat * 4, r) * 0.45)
    out = out[:total]
    out = lowpass(out, 6000, 2, r)
    return np.tanh(out * 1.15)


def pad_chord_music(freqs, secs, r):
    n = int(r * secs)
    t = np.arange(n) / r
    x = np.zeros(n)
    for f in freqs:
        for det in (-0.004, 0.0, 0.004):
            x += signal.sawtooth(2 * np.pi * f * (1 + det) * t) / (3 * len(freqs))
    shape = np.sin(np.pi * t / secs) ** 1.5
    return 0.5 * lowpass(x, 1800, 2, r) * shape


# ---------------------------------------------------------------- output
def write(path, samples, rate):
    peak = max(1e-9, float(np.max(np.abs(samples))))
    gain = 0.85 / peak  # every effect peaks at the same level
    pcm = (np.clip(samples * gain, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)
    for name, samples in build(rng).items():
        write(out / f"{name}.wav", samples, MUSIC_RATE if name == "music" else RATE)
    print("wrote", len(list(out.glob("*.wav"))), "files to", out)


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else Path("app/assets/audio"))
