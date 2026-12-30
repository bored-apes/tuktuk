import AppKit

/// Something a tap can do. The raw value is what gets saved in settings.
enum Action: String, CaseIterable {
    case spaceLeft, spaceRight, missionControl, previousApp, screenshot
    case playPause, nextTrack, previousTrack, mute, screenOff, open, nothing

    var title: String {
        switch self {
        case .spaceLeft: return "Slide Left"
        case .spaceRight: return "Slide Right"
        case .missionControl: return "Mission Control"
        case .previousApp: return "Switch to Previous App"
        case .screenshot: return "Take Screenshot"
        case .playPause: return "Play or Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .mute: return "Mute or Unmute"
        case .screenOff: return "Turn Screen Off"
        case .open: return "Open App or File…"
        case .nothing: return "Do Nothing"
        }
    }

    /// Does it. Returns a problem to show in the menu, or nil if it went fine.
    func perform(path: String?) -> String? {
        switch self {
        case .spaceLeft: return press(123, [.maskControl, .maskSecondaryFn, .maskNumericPad])
        case .spaceRight: return press(124, [.maskControl, .maskSecondaryFn, .maskNumericPad])
        case .previousApp: return press(48, .maskCommand, holding: 55)
        case .playPause: return pressMedia(16)
        case .nextTrack: return pressMedia(17)
        case .previousTrack: return pressMedia(18)
        case .mute: return pressMedia(7)
        case .missionControl: return open("/System/Applications/Mission Control.app")
        case .screenOff: return run("/usr/bin/pmset", ["displaysleepnow"])
        case .screenshot: return screenshot()
        case .open: return open(path ?? "")
        case .nothing: return nil
        }
    }

    /// Asks macOS for permission to press keys; shows its prompt if needed.
    @discardableResult
    static func askToPressKeys() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Seconds since a real key press or click. Never looks at which key.
    static func secondsSinceInput() -> Double {
        [CGEventType.keyDown, .keyUp, .leftMouseDown, .leftMouseUp].map {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0)
        }.min()!
    }

    private static let needsAccessibility = "Needs Accessibility permission"

    private func press(_ key: CGKeyCode, _ flags: CGEventFlags,
                       holding modifier: CGKeyCode? = nil) -> String? {
        guard Self.askToPressKeys() else { return Self.needsAccessibility }
        func post(_ key: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
        if let modifier { post(modifier, true, flags) }
        post(key, true, flags)
        post(key, false, modifier == nil ? [] : flags)
        if let modifier { post(modifier, false, []) }
        return nil
    }

    /// The play, skip and mute keys are a special kind of event.
    private func pressMedia(_ key: Int) -> String? {
        guard Self.askToPressKeys() else { return Self.needsAccessibility }
        for state in [0xA, 0xB] {      // down, up
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                               modifierFlags: .init(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: key << 16 | state << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
        return nil
    }

    private func open(_ path: String) -> String? {
        NSWorkspace.shared.open(URL(fileURLWithPath: path)) ? nil : "Couldn't open it"
    }

    private func run(_ tool: String, _ arguments: [String]) -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: tool)
        task.arguments = arguments
        do { try task.run() } catch { return "Failed" }
        return nil
    }

    private func screenshot() -> String? {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            return "Needs Screen Recording permission"
        }
        var now = time(nil), parts = tm(), name = [CChar](repeating: 0, count: 64)
        localtime_r(&now, &parts)
        strftime(&name, name.count, "TukTuk %Y-%m-%d at %H.%M.%S.png", &parts)
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        // -x: no shutter sound, which the microphone would hear.
        return run("/usr/sbin/screencapture",
                   ["-x", desktop.appendingPathComponent(String(cString: name)).path])
    }
}
