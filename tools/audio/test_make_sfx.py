import hashlib
import tempfile
import unittest
import wave
from pathlib import Path

import make_sfx

EXPECTED = {"tell", "tell_heavy", "tell_flurry", "hit", "perfect", "guard", "slip", "down", "defeat", "count", "bell", "win", "lose", "music", "punch", "hit_taken", "super", "guard_up", "crowd", "hit2", "hit3", "grunt", "cheer", "gasp"}


def digest(folder):
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(Path(folder).glob("*.wav"))}


class MakeSfx(unittest.TestCase):
    def test_same_bytes_every_run_and_every_sound_present(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            make_sfx.main(Path(a))
            make_sfx.main(Path(b))
            self.assertEqual(digest(a), digest(b))
            self.assertEqual({n[:-4] for n in digest(a)}, EXPECTED)

    def test_files_are_short_mono_16_bit(self):
        with tempfile.TemporaryDirectory() as a:
            make_sfx.main(Path(a))
            for p in Path(a).glob("*.wav"):
                with wave.open(str(p)) as w:
                    self.assertEqual((w.getnchannels(), w.getsampwidth()), (1, 2))
                    self.assertLess(w.getnframes() / w.getframerate(), 20.0 if p.stem == "music" else 3.5, p.name)

    def test_committed_files_match_the_script(self):
        repo = Path(__file__).resolve().parents[2]
        with tempfile.TemporaryDirectory() as a:
            make_sfx.main(Path(a))
            committed = digest(repo / "app" / "assets" / "audio")
            for name, h in digest(a).items():
                self.assertEqual(h, committed.get(name), name)


if __name__ == "__main__":
    unittest.main()
