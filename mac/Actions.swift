import AppKit

enum Gesture: String { case left = "Left", right = "Right", triple = "Three taps" }

enum Actions {
    /// Does the gesture's action and returns what happened, for the menu.
    static func perform(_ gesture: Gesture) -> String {
        switch gesture {
        case .left: return slide(arrow: 123, "Slid left")
        case .right: return slide(arrow: 124, "Slid right")
        case .triple: return screenshot()
        }
    }

    /// Asks macOS for permission to press keys; shows its prompt if needed.
    @discardableResult
    static func askToPressKeys() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Control-Arrow moves between desktops and full-screen apps.
    private static func slide(arrow: CGKeyCode, _ done: String) -> String {
        guard askToPressKeys() else { return "Needs Accessibility permission" }
        for down in [true, false] {
            let key = CGEvent(keyboardEventSource: nil, virtualKey: arrow, keyDown: down)
            key?.flags = down ? [.maskControl, .maskSecondaryFn, .maskNumericPad] : []
            key?.post(tap: .cghidEventTap)
        }
        return done
    }

    private static func screenshot() -> String {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            return "Needs Screen Recording permission"
        }
        var now = time(nil), parts = tm(), name = [CChar](repeating: 0, count: 64)
        localtime_r(&now, &parts)
        strftime(&name, name.count, "TukTuk %Y-%m-%d at %H.%M.%S.png", &parts)
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // -x: no shutter sound, which the microphone would hear.
        task.arguments = ["-x", desktop.appendingPathComponent(String(cString: name)).path]
        do { try task.run() } catch { return "Screenshot failed" }
        return "Screenshot saved to Desktop"
    }

    /// Seconds since a real key press or click. Never looks at which key.
    static func secondsSinceInput() -> Double {
        [CGEventType.keyDown, .keyUp, .leftMouseDown, .leftMouseUp].map {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0)
        }.min()!
    }
}
