"""Renders the spoken "Tap!" cue with eSpeak NG (pip install espeakng-loader).

Run once by hand; the resulting WAV is committed. Not part of CI.
  python3 tools/audio/make_voice.py app/assets/audio
"""
import ctypes
import struct
import sys
import wave

import espeakng_loader

AUDIO_OUTPUT_SYNCHRONOUS = 2
RATE_OUT = 22050


def render(text, voice="en-us+m3", speed=150, pitch=70):
    lib = ctypes.CDLL(espeakng_loader.get_library_path())
    rate = lib.espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, espeakng_loader.get_data_path().encode(), 0)
    assert rate > 0, rate
    lib.espeak_SetVoiceByName(voice.encode())
    lib.espeak_SetParameter(1, speed, 0)  # rate
    lib.espeak_SetParameter(3, pitch, 0)  # pitch
    lib.espeak_SetParameter(2, 100, 0)  # volume
    pcm = []
    CB = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(ctypes.c_short), ctypes.c_int, ctypes.c_void_p)

    def cb(wav, n, events):
        if wav and n > 0:
            pcm.extend(wav[i] for i in range(n))
        return 0

    cbf = CB(cb)
    lib.espeak_SetSynthCallback(cbf)
    data = text.encode() + b"\0"
    lib.espeak_Synth(data, len(data), 0, 0, 0, 1, None, None)
    lib.espeak_Synchronize()
    return pcm, rate


def main(out_dir):
    pcm, rate = render("Tap!")
    peak = max(abs(x) for x in pcm) or 1
    gain = 0.95 * 32767 / peak
    samples = [int(x * gain) for x in pcm]
    # Resample to 22050 if needed (linear).
    if rate != RATE_OUT:
        n = int(len(samples) * RATE_OUT / rate)
        samples = [samples[min(len(samples) - 1, int(i * rate / RATE_OUT))] for i in range(n)]
    with wave.open(f"{out_dir}/tap_voice.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE_OUT)
        w.writeframes(b"".join(struct.pack("<h", s) for s in samples))
    print(len(samples) / RATE_OUT, "s")


if __name__ == "__main__":
    main(sys.argv[1])
