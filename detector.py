"""Finds double and triple taps in a mono audio stream and measures how loud they are."""
from dataclasses import dataclass

import numpy as np

RATE = 48000
BLOCK = 240              # 5 ms
PEAK_BLOCKS = 3          # the tap's peak is within the first 15 ms
TAIL_BLOCKS = (8, 12)    # by 40-60 ms a tap has died away; speech has not
TAIL_RATIO = 0.35        # tail must be below this fraction of the peak
MIN_LEVEL = 0.002        # ignore anything quieter than this
NOISE_RATIO = 6.0        # a tap must be this many times the background level
GAP = (0.09, 0.35)       # seconds allowed between one tap and the next
MAX_TAPS = 3
WARMUP_BLOCKS = 100      # learn the background level for 0.5 s first


@dataclass
class TapGroup:
    count: int           # 2 or 3
    level_db: float      # average loudness of the taps
    clip: np.ndarray     # raw audio, kept for training a model later


class TapDetector:
    def __init__(self):
        self.rest = np.zeros(0, np.float32)
        self.history = np.zeros(0, np.float32)
        self.last_sample = 0.0
        self.block_no = 0
        self.floor = 0.0005
        self.start = None        # block where the current candidate began
        self.peak = self.tail = 0.0
        self.taps = []           # (block, peak) of each tap in this group

    def feed(self, audio):
        """Add samples of any length; return the tap groups they completed."""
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

        if self.block_no <= WARMUP_BLOCKS:
            self.floor += 0.05 * (level - self.floor)
            return None

        if self.start is None:
            if level > max(MIN_LEVEL, NOISE_RATIO * self.floor):
                self.start, self.peak, self.tail = self.block_no, level, 0.0
            else:
                self.floor += 0.02 * (level - self.floor)
                # Too late for another tap, so the group is complete.
                if self.taps and ((self.block_no - self.taps[-1][0])
                                  * BLOCK / RATE > GAP[1]):
                    return self._finish()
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
            if len(self.taps) < 2:
                self.taps = []
            return None
        return self._tap(start, self.peak)

    def _tap(self, start, peak):
        if self.taps:
            gap = (start - self.taps[-1][0]) * BLOCK / RATE
            if gap < GAP[0]:            # an echo of the same tap
                return None
        self.taps.append((start, peak))
        return self._finish() if len(self.taps) == MAX_TAPS else None

    def _finish(self):
        taps, self.taps = self.taps, []
        if len(taps) < 2:
            return None
        level_db = np.mean([20 * np.log10(peak) for _, peak in taps])
        # Keep 50 ms before the first tap and 60 ms after the last one.
        first = self.block_no - taps[0][0] + 10
        last = self.block_no - taps[-1][0] - TAIL_BLOCKS[1]
        clip = self.history[-first * BLOCK:len(self.history) - last * BLOCK]
        return TapGroup(len(taps), float(level_db), clip.copy())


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
