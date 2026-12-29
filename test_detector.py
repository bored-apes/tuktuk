"""Synthetic checks; no microphone needed. Run: python -m unittest"""
import unittest

import numpy as np

from detector import RATE, TapDetector, fit_threshold
from tapside import decide


def sound(taps, seconds=2.0):
    """Quiet noise plus decaying clicks given as (time, amplitude)."""
    rng = np.random.default_rng(0)
    audio = rng.normal(0, 0.0002, int(RATE * seconds))
    t = np.arange(int(RATE * 0.05)) / RATE
    click = np.sin(2 * np.pi * 3000 * t) * np.exp(-t / 0.005)
    for when, amplitude in taps:
        i = int(when * RATE)
        audio[i:i + len(click)] += amplitude * click
    return audio


def detect(audio, chunk=512):
    detector, found = TapDetector(), []
    detector.feed(sound([], seconds=0.6))       # get past the warm-up
    for i in range(0, len(audio), chunk):
        found += detector.feed(audio[i:i + chunk])
    return found


class DetectorTest(unittest.TestCase):
    def test_double_tap_and_loudness(self):
        loud = detect(sound([(0.5, 0.4), (0.75, 0.4)]))
        soft = detect(sound([(0.5, 0.04), (0.75, 0.04)]))
        self.assertEqual([t.count for t in loud + soft], [2, 2])
        self.assertAlmostEqual(loud[0].level_db - soft[0].level_db, 20, delta=1)
        self.assertGreater(len(loud[0].clip), 0.3 * RATE)

    def test_triple_tap(self):
        found = detect(sound([(0.5, 0.4), (0.7, 0.4), (0.9, 0.4)]))
        self.assertEqual([t.count for t in found], [3])

    def test_noisy_room_at_startup(self):
        noise = np.random.default_rng(1).normal(0, 0.003, RATE * 5)
        self.assertEqual(TapDetector().feed(noise), [])

    def test_separate_double_taps(self):
        found = detect(sound([(0.2, 0.4), (0.4, 0.4), (1.2, 0.04), (1.4, 0.04)]))
        self.assertEqual([t.count for t in found], [2, 2])

    def test_ignores_single_and_slow_taps(self):
        self.assertEqual(detect(sound([(0.5, 0.4)])), [])
        self.assertEqual(detect(sound([(0.3, 0.4), (1.3, 0.4)])), [])

    def test_ignores_sustained_sound(self):
        audio = sound([])
        t = np.arange(RATE // 4) / RATE
        for start in (0.3, 0.8):
            i = int(start * RATE)
            audio[i:i + len(t)] += 0.3 * np.sin(2 * np.pi * 400 * t)
        self.assertEqual(detect(audio), [])

    def test_threshold(self):
        cut, accuracy = fit_threshold([-10, -12, -11], [-25, -22, -24])
        self.assertTrue(-22 < cut < -12)
        self.assertEqual(accuracy, 1.0)

    def test_decide(self):
        self.assertEqual(decide(2, -18, -25, 9, 9)[0], "LEFT")
        self.assertEqual(decide(2, -30, -25, 9, 9)[0], "RIGHT")
        self.assertEqual(decide(3, -25, -25, 9, 9)[0], "TRIPLE")
        self.assertIsNone(decide(2, -24.2, -25, 9, 9)[0])     # unclear side
        self.assertIsNone(decide(2, -18, -25, 0.2, 9)[0])     # typing
        self.assertIsNone(decide(2, -18, -25, 9, 0.2)[0])     # just acted


if __name__ == "__main__":
    unittest.main()
