import AppKit
import AVFoundation
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let inputQuiet = 1.0    // ignore taps just after typing or clicking
    private static let cooldown = 1.0      // seconds to wait after an action

    private let microphone = Microphone()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let gestures = Gesture.allCases.map { gesture in
        let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        item.representedObject = gesture
        return item
    }
    private let pause = NSMenuItem(title: "", action: #selector(togglePause), keyEquivalent: "")
    private let login = NSMenuItem(title: "Start at Login", action: #selector(toggleLogin),
                                   keyEquivalent: "")
    private var calibration: Calibration?
    private var window: CalibrationWindow?
    private var paused = false, asleep = false
    private var lastAction = 0.0
    private var message = "Listening"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let icon = NSImage(systemSymbolName: "hand.tap", accessibilityDescription: "TukTuk")
        icon?.isTemplate = true
        item.button?.image = icon
        let menu = NSMenu()
        menu.delegate = self
        menu.items = [status, .separator()] + gestures + [.separator(), pause,
                      NSMenuItem(title: "Calibrate…", action: #selector(calibrate),
                                 keyEquivalent: ""),
                      login, .separator(),
                      NSMenuItem(title: "Quit TukTuk",
                                 action: #selector(NSApplication.terminate(_:)),
                                 keyEquivalent: "")]
        item.menu = menu

        let saved = UserDefaults.standard
        if saved.object(forKey: "threshold") != nil {
            calibration = Calibration(
                threshold: saved.double(forKey: "threshold"),
                leftIsLouder: saved.object(forKey: "leftIsLouder") as? Bool ?? true)
        }

        // An open microphone keeps a Mac awake, so let go when the screen sleeps.
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(screenSlept),
                              name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(screenWoke),
                              name: NSWorkspace.screensDidWakeNotification, object: nil)

        microphone.onTaps = { [weak self] in self?.heard($0) }
        AVCaptureDevice.requestAccess(for: .audio) { _ in
            DispatchQueue.main.async {
                self.updateMicrophone()
                if self.calibration == nil { self.calibrate() }
            }
        }
    }

    /// Opening the app again shows setup, in case the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        calibrate()
        return false
    }

    private func updateMicrophone() {
        let wanted = !asleep && (!paused || window != nil)
        if AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            message = "Needs Microphone permission"
        } else if !wanted {
            microphone.stop()
        } else if !microphone.running {
            message = microphone.start() ? "Listening" : "No built-in microphone found"
        }
        item.button?.appearsDisabled = !microphone.running
    }

    private func heard(_ group: TapGroup) {
        if let window { return window.heard(group) }
        guard let calibration else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastAction < Self.cooldown
            || Action.secondsSinceInput() < Self.inputQuiet { return }

        guard let gesture = Gesture.from(group, calibration) else {
            message = "Last tap: left or right was unclear"
            return
        }
        if gesture.action == .nothing { return }
        let problem = gesture.action.perform(path: gesture.path)
        message = "\(gesture.title): \(problem ?? gesture.actionTitle)"
        lastAction = ProcessInfo.processInfo.systemUptime
        item.button?.highlight(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.item.button?.highlight(false)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in gestures {
            guard let gesture = item.representedObject as? Gesture else { continue }
            item.title = "\(gesture.title): \(gesture.actionTitle)"
            item.submenu = NSMenu()
            for action in Action.allCases {
                let choice = NSMenuItem(title: action.title, action: #selector(choose),
                                        keyEquivalent: "")
                choice.representedObject = (gesture, action)
                choice.state = gesture.action == action ? .on : .off
                item.submenu?.addItem(choice)
            }
        }
        status.title = paused ? "Paused" : message
        pause.title = paused ? "Resume" : "Pause"
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let (gesture, action) = sender.representedObject as? (Gesture, Action)
        else { return }
        if action != .open { return gesture.choose(action) }
        let panel = NSOpenPanel()
        panel.message = "Choose what \(gesture.title.lowercased()) should open."
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            gesture.choose(.open, path: url.path)
        }
    }

    @objc private func togglePause() {
        paused.toggle()
        updateMicrophone()
    }

    @objc private func calibrate() {
        if window == nil {
            window = CalibrationWindow(save: { [weak self] result in
                self?.calibration = result
                UserDefaults.standard.set(result.threshold, forKey: "threshold")
                UserDefaults.standard.set(result.leftIsLouder, forKey: "leftIsLouder")
            }, closed: { [weak self] in
                DispatchQueue.main.async {
                    self?.window = nil
                    self?.updateMicrophone()
                }
            })
            updateMicrophone()
        }
        window?.open()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func screenSlept() { asleep = true; updateMicrophone() }
    @objc private func screenWoke() { asleep = false; updateMicrophone() }
}

let delegate = App()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
