// Checks which gesture a tap becomes. Uses its own settings, not the app's.
import Foundation

@main struct Test {
    static func main() {
        let calibration = Calibration(threshold: -25, leftIsLouder: true)
        let mirrored = Calibration(threshold: -25, leftIsLouder: false)
        func check(_ count: Int, _ level: Double, _ want: Gesture?,
                   _ using: Calibration, line: UInt = #line) {
            let got = Gesture.from(TapGroup(count: count, level: level), using)
            precondition(got == want, "line \(line): got \(String(describing: got))")
        }
        for gesture in Gesture.allCases {
            UserDefaults.standard.removeObject(forKey: gesture.rawValue)
        }
        check(2, -18, .left2, calibration)
        check(2, -30, .right2, calibration)
        check(2, -18, .right2, mirrored)
        check(3, -18, .left3, calibration)
        check(3, -30, .right3, calibration)
        check(2, -24.5, nil, calibration)          // unclear, and the sides differ
        check(3, -24.5, .left3, calibration)       // unclear, but both do the same
        Gesture.right3.choose(.mute)
        check(3, -24.5, nil, calibration)
        precondition(Gesture.right3.action == .mute)
        Gesture.left2.choose(.open, path: "/System/Applications/Notes.app")
        precondition(Gesture.left2.actionTitle.hasPrefix("Open Notes"))
        Gesture.left2.choose(.nothing)
        precondition(Gesture.left2.path == nil && Gesture.left2.action == .nothing)
        for gesture in Gesture.allCases {
            UserDefaults.standard.removeObject(forKey: gesture.rawValue)
        }
        print("gestures ok")
    }
}
