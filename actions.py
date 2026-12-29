"""What each tap does. Edit ACTIONS at the bottom to change it."""
import ctypes
import subprocess
import time
from ctypes import c_bool, c_double, c_int32, c_long, c_uint16, c_uint32, c_uint64, c_void_p
from pathlib import Path

_app = ctypes.CDLL("/System/Library/Frameworks/ApplicationServices.framework/"
                   "ApplicationServices")
_cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/"
                  "CoreFoundation")


def _declare(function, result, *arguments):
    function.restype, function.argtypes = result, arguments


_declare(_app.CGEventSourceSecondsSinceLastEventType, c_double, c_int32, c_uint32)
_declare(_app.CGEventCreateKeyboardEvent, c_void_p, c_void_p, c_uint16, c_bool)
_declare(_app.CGEventSetFlags, None, c_void_p, c_uint64)
_declare(_app.CGEventPost, None, c_uint32, c_void_p)
_declare(_app.AXIsProcessTrustedWithOptions, c_bool, c_void_p)
_declare(_app.CGPreflightScreenCaptureAccess, c_bool)
_declare(_app.CGRequestScreenCaptureAccess, c_bool)
_declare(_cf.CFRelease, None, c_void_p)
_declare(_cf.CFDictionaryCreate, c_void_p, c_void_p, c_void_p, c_void_p,
         c_long, c_void_p, c_void_p)

LEFT_ARROW, RIGHT_ARROW = 123, 124
CONTROL_ARROW_FLAGS = 0x40000 | 0x800000 | 0x200000   # control, fn, keypad


def seconds_since_input():
    """Seconds since a real key press or trackpad click (never which key)."""
    key_down, key_up, mouse_down, mouse_up = 10, 11, 1, 2
    return min(_app.CGEventSourceSecondsSinceLastEventType(1, event)
               for event in (key_down, key_up, mouse_down, mouse_up))


def can_press_keys():
    """Check Accessibility permission; macOS shows its prompt if it's missing."""
    key = c_void_p.in_dll(_app, "kAXTrustedCheckOptionPrompt")
    true = c_void_p.in_dll(_cf, "kCFBooleanTrue")
    options = _cf.CFDictionaryCreate(None, ctypes.byref(key), ctypes.byref(true),
                                     1, None, None)
    trusted = _app.AXIsProcessTrustedWithOptions(options)
    _cf.CFRelease(options)
    return trusted


def can_capture_screen():
    return (_app.CGPreflightScreenCaptureAccess()
            or _app.CGRequestScreenCaptureAccess())


def screenshot(folder=None):
    folder = Path(folder or Path.home() / "Desktop")
    path = folder / time.strftime("tapside %Y-%m-%d at %H.%M.%S.png")
    # -x: no shutter sound, which the microphone would hear.
    subprocess.run(["screencapture", "-x", str(path)], check=True)
    return f"screenshot saved to {path}"


def _control_arrow(arrow):
    for pressed in (True, False):
        event = _app.CGEventCreateKeyboardEvent(None, arrow, pressed)
        _app.CGEventSetFlags(event, CONTROL_ARROW_FLAGS if pressed else 0)
        _app.CGEventPost(0, event)
        _cf.CFRelease(event)


def space_left():
    """Slide to the desktop or full-screen app on the left."""
    _control_arrow(LEFT_ARROW)
    return "moved one space left"


def space_right():
    """Slide to the desktop or full-screen app on the right."""
    _control_arrow(RIGHT_ARROW)
    return "moved one space right"


ACTIONS = {"LEFT": space_left, "RIGHT": space_right, "TRIPLE": screenshot}
