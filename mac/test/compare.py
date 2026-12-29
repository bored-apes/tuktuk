"""Check that the Swift detector agrees with the Python one.

Run from the repo root: .venv/bin/python mac/test/compare.py
"""
import glob
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from detector import RATE, TapDetector  # noqa: E402


def cases():
    rng = np.random.default_rng(0)
    t = np.arange(RATE // 20) / RATE
    click = np.sin(2 * np.pi * 3000 * t) * np.exp(-t / 0.005)
    for _ in range(200):                      # random taps in random noise
        audio = rng.normal(0, rng.uniform(1e-4, 3e-3), RATE * 5)
        for when in np.cumsum(rng.uniform(0.07, 0.5, 9)) + 0.6:
            i = int(when * RATE)
            part = audio[i:i + len(click)]
            part += rng.uniform(0.01, 0.5) * click[:len(part)]
        yield audio
    for path in sorted(glob.glob(str(ROOT / "data/*/*.wav"))):
        with wave.open(path) as f:
            clip = np.frombuffer(f.readframes(f.getnframes()), "<i2") / 32767
        noise = clip[:1920]                   # room noise from before the taps
        room = np.tile(np.concatenate([noise, noise[::-1]]), 20)
        yield np.concatenate([room, clip, room])


with tempfile.TemporaryDirectory() as folder:
    binary = f"{folder}/detect"
    subprocess.run(["swiftc", "-O", "-swift-version", "5", ROOT / "mac/Detector.swift",
                    ROOT / "mac/test/main.swift", "-o", binary], check=True)
    paths, expected = [], []
    for n, audio in enumerate(cases()):
        audio = audio.astype(np.float32)
        paths.append(f"{folder}/{n}.raw")
        audio.tofile(paths[-1])
        expected.append([(g.count, g.level_db) for g in TapDetector().feed(audio)])
    lines = subprocess.run([binary, *paths], check=True, capture_output=True,
                           text=True).stdout.split("\n")

wrong = 0
for n, want in enumerate(expected):
    got = [(int(c), float(db)) for c, db in (g.split(":") for g in lines[n].split())]
    if len(got) != len(want) or any(a != c or abs(b - d) > 0.02
                                    for (a, b), (c, d) in zip(got, want)):
        wrong += 1
        print("differs:", n, got, want)
print(f"{len(expected)} recordings, {sum(map(len, expected))} tap groups, "
      f"{wrong} differences")
sys.exit(bool(wrong))
