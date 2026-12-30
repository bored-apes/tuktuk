# TukTuk

Tap your MacBook with a fingernail to switch desktops or take a screenshot.

| Tap | Does this at first |
|---|---|
| Two, left side | Slide to the desktop or full-screen app on the left |
| Two, right side | Slide to the desktop or full-screen app on the right |
| Three, left side | Save a screenshot to the Desktop |
| Three, right side | Save a screenshot to the Desktop |

To change any of them, click the hand icon in the menu bar and pick from: slide
left or right, Mission Control, previous app, screenshot, play or pause, next or
previous track, mute, turn the screen off, open any app or file, or nothing.

TukTuk is a small native menu bar app for MacBooks with macOS 13 or later. On an
M1 MacBook Air it uses about 11 MB of memory and 0.1% CPU. macOS's own audio
service uses about 2% of one core while any app listens to the microphone.

## Install

1. Download `TukTuk.zip` from
   [Releases](https://github.com/bored-apes/tuktuk/releases/latest), unzip it and move `TukTuk.app` to Applications.
2. Open it. TukTuk isn't notarized by Apple, so macOS blocks it the first time:
   go to System Settings > Privacy & Security and click **Open Anyway**.
3. Allow the microphone, then follow the short setup to teach it your taps.
   Tick **Start TukTuk when I log in** at the end if you want it always on.
4. Allow TukTuk under Accessibility (to slide) and, after your first three-tap
   screenshot, under Screen Recording.

### Updating

Quit TukTuk, replace it in Applications and open it. If macOS says a permission is
missing although it looks switched on, remove TukTuk from that list with the minus
button, then allow it again. Your taps and chosen actions are kept.

## Privacy

TukTuk measures loudness as sound arrives. It never records, saves or sends
audio, and has no network code. macOS shows its orange microphone dot while
TukTuk listens. **Pause** in the menu turns the microphone off, and so does the
screen going to sleep.

## Limits

- Loudness mixes up *where* you tap with *how hard*: a gentle tap on the near
  side can seem to come from the far side. Unclear taps are ignored.
- TukTuk ignores taps within a second of typing, clicking or its last action.
- Other sharp double sounds, such as music with clicks, can set it off.

## Build

Needs Apple's command line tools (`xcode-select --install`).

```bash
mac/build.sh
```

This makes `mac/build/TukTuk.app` and `mac/build/TukTuk.zip`.

## License

[MIT](LICENSE)

## Python prototype

The original version, kept for experiments and for training a model later.

### Setup

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

### Use

```bash
.venv/bin/python tapside.py calibrate
.venv/bin/python tapside.py listen   # only prints what it hears
.venv/bin/python tapside.py run      # does something
```

| Tap | Action |
|---|---|
| Two, left | Slide to the desktop or full-screen app on the left (Control-Left) |
| Two, right | Slide to the desktop or full-screen app on the right (Control-Right) |
| Three, anywhere | Save a screenshot to the Desktop |

Taps in a group must be at most 0.35 seconds apart. A double tap acts after that
long, because it has to wait for a possible third tap.

Change the actions in `actions.py`. `run` ignores taps that are too close to call,
within a second of typing or clicking, or within a second of the last action.
It needs Accessibility permission for the app you run it from, plus Screen
Recording for screenshots.

macOS asks for microphone access the first time. Tap about equally hard on
both sides, at the same distance from the edge each time.

### Limits

Loudness mixes up *where* you tap with *how hard*: a gentle left tap can look
like a right tap. macOS exposes the mics as one channel, so comparing arrival
times between them isn't possible here.

### Training a model later

Calibration saves every double tap as a WAV in `data/left` and `data/right`.
Run it several times, varying how hard you tap, to build a dataset. A model can
use the tap's tone as well as its loudness. `data/` stays out of git.

### Tests

```bash
.venv/bin/python -m unittest
```
