"""Tell whether you double-tapped the left or right side of a MacBook.

    python tapside.py calibrate    teach it your taps (do this first)
    python tapside.py listen       print LEFT or RIGHT for each double tap
    python tapside.py run          left: move one space left; right: screenshot
"""
import argparse
import json
import queue
import subprocess
import sys
import time
import wave
from pathlib import Path

import numpy as np
import sounddevice as sd

from detector import RATE, DoubleTapDetector, fit_threshold

HERE = Path(__file__).parent
CALIBRATION = HERE / "calibration.json"
DATA = HERE / "data"
UNSURE_DB = 1.5      # do nothing this close to the threshold
INPUT_QUIET = 1.0    # ignore taps this soon after a key press or click
COOLDOWN = 1.0       # seconds to wait after an action


def builtin_mic():
    """Prefer the Mac's own mic, even if an iPhone or headset is the default."""
    for i, device in enumerate(sd.query_devices()):
        if device["max_input_channels"] and "MacBook" in device["name"]:
            return i
    sys.exit("No built-in MacBook microphone found. Use --device; "
             "list devices with: python -m sounddevice")


def double_taps(device):
    """Yield double taps from the microphone forever."""
    chunks = queue.Queue()
    detector = DoubleTapDetector()

    def callback(indata, frames, when, status):
        if status:
            print(status, file=sys.stderr)
        chunks.put(indata[:, 0].copy())

    with sd.InputStream(device=device, samplerate=RATE, channels=1,
                        dtype="float32", callback=callback):
        started, heard = time.time(), False
        while True:
            chunk = chunks.get()
            heard = heard or bool(np.any(chunk))
            if not heard and time.time() - started > 3:
                sys.exit("The microphone is sending pure silence. Allow your "
                         "terminal app in System Settings > Privacy & Security "
                         "> Microphone, then restart it.")
            yield from detector.feed(chunk)


def save_clip(side, clip):
    folder = DATA / side
    folder.mkdir(parents=True, exist_ok=True)
    with wave.open(str(folder / f"{time.time_ns()}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((np.clip(clip, -1, 1) * 32767).astype("<i2").tobytes())


def calibrate(device, count):
    levels = {}
    for side in ("left", "right"):
        input(f"\nPress Enter, then double-tap the {side.upper()} side "
              f"{count} times, pausing about a second between each. ")
        time.sleep(0.5)          # let the sound of the Enter key pass
        levels[side] = []
        taps = double_taps(device)
        for n in range(1, count + 1):
            tap = next(taps)
            levels[side].append(tap.level_db)
            save_clip(side, tap.clip)
            print(f"  {n}/{count}  {tap.level_db:.1f} dB")
        taps.close()

    threshold, accuracy = fit_threshold(levels["left"], levels["right"])
    if np.median(levels["left"]) <= np.median(levels["right"]):
        sys.exit("\nLeft taps were not louder than right taps, so loudness "
                 "can't separate them. Nothing saved; try again with even taps.")
    CALIBRATION.write_text(json.dumps(
        {"threshold_db": threshold, "levels": levels}, indent=2))
    print(f"\nSaved. Threshold {threshold:.1f} dB separates {accuracy:.0%} "
          "of these taps.")
    if accuracy < 0.9:
        print("The two sides overlap, so expect mistakes.")


def load_threshold():
    if not CALIBRATION.exists():
        sys.exit("Not calibrated yet. Run: python tapside.py calibrate")
    return json.loads(CALIBRATION.read_text())["threshold_db"]


def decide(level_db, threshold, input_age, action_age):
    """Return (side or None, reason for ignoring the tap)."""
    if action_age < COOLDOWN:
        return None, "too soon after the last action"
    if input_age < INPUT_QUIET:
        return None, "you were typing or clicking"
    if abs(level_db - threshold) < UNSURE_DB:
        return None, "too close to call"
    return ("LEFT" if level_db > threshold else "RIGHT"), ""


def run(device):
    from actions import (ACTIONS, can_capture_screen, can_press_keys,
                         seconds_since_input)
    threshold = load_threshold()
    if not can_press_keys():
        sys.exit("Allow the app running this in System Settings > Privacy & "
                 "Security > Accessibility, then run this again.")
    if not can_capture_screen():
        sys.exit("Allow the app running this in System Settings > Privacy & "
                 "Security > Screen & System Audio Recording, then run this again.")
    print("Running. Left: one space left. Right: screenshot. Ctrl+C to stop.")
    last_action = float("-inf")
    for tap in double_taps(device):
        side, reason = decide(tap.level_db, threshold, seconds_since_input(),
                              time.monotonic() - last_action)
        if side is None:
            print(f"ignored  {tap.level_db:.1f} dB, {reason}", flush=True)
            continue
        try:
            print(f"{side:<7}  {tap.level_db:.1f} dB, {ACTIONS[side]()}", flush=True)
        except (OSError, subprocess.CalledProcessError) as error:
            print(f"{side:<7}  action failed: {error}", file=sys.stderr)
        last_action = time.monotonic()


def listen(device):
    threshold = load_threshold()
    print("Listening. Double-tap either side; Ctrl+C to stop.")
    for tap in double_taps(device):
        side = "LEFT " if tap.level_db >= threshold else "RIGHT"
        print(f"{side}  {tap.level_db:.1f} dB "
              f"({tap.level_db - threshold:+.1f} from threshold)", flush=True)


def main():
    parser = argparse.ArgumentParser(description="Left/right double-tap detector")
    parser.add_argument("command", choices=["calibrate", "listen", "run"])
    parser.add_argument("--device", type=int, help="input device number")
    parser.add_argument("--count", type=int, default=10,
                        help="double taps per side when calibrating")
    args = parser.parse_args()
    if args.count < 1:
        parser.error("--count must be at least 1")
    device = builtin_mic() if args.device is None else args.device
    try:
        if args.command == "calibrate":
            calibrate(device, args.count)
        elif args.command == "run":
            run(device)
        else:
            listen(device)
    except KeyboardInterrupt:
        print("\nStopped.")


if __name__ == "__main__":
    main()
