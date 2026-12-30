import AppKit
import ServiceManagement

/// Learns how loud each side sounds. Exists only while it is open.
final class CalibrationWindow: NSObject, NSWindowDelegate {
    private enum Step { case intro, left, right, failed, done }
    private static let needed = 8

    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 210),
                                  styleMask: [.titled, .closable], backing: .buffered,
                                  defer: false)
    private let heading = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let progress = NSProgressIndicator()
    private let login = NSButton(checkboxWithTitle: "Start TukTuk when I log in",
                                 target: nil, action: nil)
    private let button = NSButton(title: "", target: nil, action: nil)
    private var step = Step.intro
    private var left: [Double] = [], right: [Double] = []
    private let save: (Calibration) -> Void
    private let closed: () -> Void

    init(save: @escaping (Calibration) -> Void, closed: @escaping () -> Void) {
        self.save = save
        self.closed = closed
        super.init()
        heading.font = .boldSystemFont(ofSize: 17)
        detail.preferredMaxLayoutWidth = 372
        progress.isIndeterminate = false
        progress.maxValue = Double(Self.needed)
        button.target = self
        button.action = #selector(next)
        button.keyEquivalent = "\r"

        let stack = NSStackView(views: [heading, detail, progress, login, button])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        window.contentView = stack
        window.title = "Set Up TukTuk"
        window.isReleasedWhenClosed = false
        window.delegate = self
        show(.intro)
        window.center()
    }

    func open() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { closed() }

    func heard(_ group: TapGroup) {
        guard step == .left || step == .right else { return }
        if Action.secondsSinceInput() < 1 { return }
        if group.count != 2 {
            detail.stringValue = "That was three taps. Use two for this part."
            return
        }
        if step == .left { left.append(group.level) } else { right.append(group.level) }
        let count = step == .left ? left.count : right.count
        progress.doubleValue = Double(count)
        detail.stringValue = "Heard \(count) of \(Self.needed). Pause a second between each."
        if count < Self.needed { return }
        if step == .left { return show(.right) }
        guard let result = Calibration(left: left, right: right) else { return show(.failed) }
        save(result)
        show(.done)
    }

    @objc private func next() {
        switch step {
        case .intro, .failed:
            left = []
            right = []
            show(.left)
        case .done:
            if login.state == .on { try? SMAppService.mainApp.register() }
            window.close()
            Action.askToPressKeys()
        case .left, .right: break
        }
    }

    private func show(_ new: Step) {
        step = new
        let tapping = new == .left || new == .right
        progress.isHidden = !tapping
        progress.doubleValue = 0
        button.isHidden = tapping
        login.isHidden = new != .done || SMAppService.mainApp.status == .enabled
        switch new {
        case .intro:
            heading.stringValue = "Teach TukTuk your taps"
            detail.stringValue = "Tap the body of your Mac beside the keyboard with a "
                + "fingernail, in a quiet room. Use about the same strength on both sides."
            button.title = "Start"
        case .left, .right:
            let side = new == .left ? "LEFT" : "RIGHT"
            heading.stringValue = "Double-tap the \(side) side"
            detail.stringValue = "Do it \(Self.needed) times. Pause a second between each."
        case .failed:
            heading.stringValue = "Both sides sounded alike"
            detail.stringValue = "Tap nearer the left and right edges, equally hard each time."
            button.title = "Try Again"
        case .done:
            heading.stringValue = "You're set"
            detail.stringValue = "Two taps slide between desktops and three take a screenshot. "
                + "Click the hand icon in the menu bar to change what each does. macOS "
                + "will ask you to allow TukTuk under Accessibility."
            button.title = "Done"
        }
    }
}
