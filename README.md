# tapside

Double-tap your MacBook with a fingernail and it prints `LEFT` or `RIGHT`.

The mics are on the left, so left taps sound louder. Calibration finds the
loudness that best separates your left taps from your right taps.

## Setup

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

## Use

```bash
.venv/bin/python tapside.py calibrate
.venv/bin/python tapside.py listen   # only prints the side
.venv/bin/python tapside.py run      # does something
```

| Double tap | Action |
|---|---|
| Left | Slide to the desktop or full-screen app on the left (Control-Left) |
| Right | Save a screenshot to the Desktop |

Change these in `actions.py`. `run` ignores taps that are too close to call,
within a second of typing or clicking, or within a second of the last action.
It needs Accessibility and Screen Recording permission for the app you run it
from.

macOS asks for microphone access the first time. Tap about equally hard on
both sides, at the same distance from the edge each time.

## Limits

Loudness mixes up *where* you tap with *how hard*: a gentle left tap can look
like a right tap. macOS exposes the mics as one channel, so comparing arrival
times between them isn't possible here.

## Training a model later

Calibration saves every double tap as a WAV in `data/left` and `data/right`.
Run it several times, varying how hard you tap, to build a dataset. A model can
use the tap's tone as well as its loudness. `data/` stays out of git.

## Tests

```bash
.venv/bin/python -m unittest
```
