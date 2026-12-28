"""Finds double taps in a mono audio stream and measures how loud they are."""
from dataclasses import dataclass

import numpy as np

RATE = 48000
BLOCK = 240              # 5 ms
PEAK_BLOCKS = 3          # the tap's peak is within the first 15 ms
TAIL_BLOCKS = (8, 12)    # by 40-60 ms a tap has died away; speech has not
TAIL_RATIO = 0.35        # tail must be below this fraction of the peak
MIN_LEVEL = 0.002        # ignore anything quieter than this
NOISE_RATIO = 6.0        # a tap must be this many times the background level
GAP = (0.09, 0.60)       # seconds allowed between the two taps


@dataclass
class DoubleTap:
    level_db: float      # average loudness of the two taps
    clip: np.ndarray     # raw audio, kept for training a model later


class DoubleTapDetector:
    def __init__(self):
        self.rest = np.zeros(0, np.float32)
        self.history = np.zeros(0, np.float32)
        self.last_sample = 0.0
        self.block_no = 0
        self.floor = 0.0005
        self.start = None        # block where the current candidate began
        self.peak = self.tail = 0.0
        self.previous = None     # (block, peak) of the last accepted tap

    def feed(self, audio):
        """Add samples of any length; return the double taps they completed."""
        audio = np.concatenate([self.rest, np.asarray(audio, np.float32)])
        whole = len(audio) // BLOCK * BLOCK
        self.rest = audio[whole:]
        found = []
        for i in range(0, whole, BLOCK):
            result = self._block(audio[i:i + BLOCK])
            if result:
                found.append(result)
        return found

    def _block(self, block):
        self.history = np.concatenate([self.history, block])[-RATE:]
        # Sample differences remove low rumble and emphasise sharp clicks.
        level = float(np.abs(np.diff(block, prepend=self.last_sample)).max())
        self.last_sample = block[-1]
        self.block_no += 1

        if self.start is None:
            if level > max(MIN_LEVEL, NOISE_RATIO * self.floor):
                self.start, self.peak, self.tail = self.block_no, level, 0.0
            else:
                self.floor += 0.02 * (level - self.floor)
            return None

        age = self.block_no - self.start
        if age < PEAK_BLOCKS:
            self.peak = max(self.peak, level)
        if age >= TAIL_BLOCKS[0]:
            self.tail = max(self.tail, level)
        if age < TAIL_BLOCKS[1]:
            return None

        start, self.start = self.start, None
        if self.tail > TAIL_RATIO * self.peak:      # sustained sound, not a tap
            self.floor += 0.3 * (self.tail - self.floor)
            self.previous = None
            return None
        return self._tap(start, self.peak)

    def _tap(self, start, peak):
        previous, self.previous = self.previous, (start, peak)
        if previous is None:
            return None
        gap = (start - previous[0]) * BLOCK / RATE
        if not GAP[0] <= gap <= GAP[1]:
            return None
        self.previous = None
        level_db = 10 * np.log10(previous[1] * peak)   # mean of the two in dB
        blocks = self.block_no - previous[0] + 10      # include 50 ms lead-in
        return DoubleTap(float(level_db), self.history[-blocks * BLOCK:].copy())


def fit_threshold(left, right):
    """Best loudness cut-off. Returns (threshold, fraction it gets right)."""
    left, right = np.asarray(left), np.asarray(right)
    levels = np.unique(np.concatenate([left, right]))
    cuts = (levels[:-1] + levels[1:]) / 2 if len(levels) > 1 else levels
    middle = (np.median(left) + np.median(right)) / 2
    cuts = np.append(cuts, middle)
    scores = np.array([((left >= c).sum() + (right < c).sum())
                       / (len(left) + len(right)) for c in cuts])
    best = cuts[scores == scores.max()]
    return float(best[np.argmin(np.abs(best - middle))]), float(scores.max())
