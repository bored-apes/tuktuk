import AppKit
import AVFoundation
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let unsureDB = 1.5      // do nothing this close to the threshold
    private static let inputQuiet = 1.0    // ignore taps just after typing or clicking
    private static let cooldown = 1.0      // seconds to wait after an action

    private let microphone = Microphone()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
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
        menu.items = [status, .separator(), pause,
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
            || Actions.secondsSinceInput() < Self.inputQuiet { return }

        let gesture: Gesture
        let margin = group.level - calibration.threshold
        if group.count == 3 {
            gesture = .triple
        } else if abs(margin) < Self.unsureDB {
            message = "Last tap: too close to call"
            return
        } else {
            gesture = (margin > 0) == calibration.leftIsLouder ? .left : .right
        }
        message = "\(gesture.rawValue): \(Actions.perform(gesture))"
        lastAction = ProcessInfo.processInfo.systemUptime
        item.button?.highlight(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.item.button?.highlight(false)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        status.title = paused ? "Paused" : message
        pause.title = paused ? "Resume" : "Pause"
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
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
