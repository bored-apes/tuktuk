import Foundation

/// A tap pattern, and the action the user chose for it.
enum Gesture: String, CaseIterable {
    case left2, right2, left3, right3

    var title: String {
        switch self {
        case .left2: return "Two Taps Left"
        case .right2: return "Two Taps Right"
        case .left3: return "Three Taps Left"
        case .right3: return "Three Taps Right"
        }
    }

    var action: Action {
        if let saved = UserDefaults.standard.string(forKey: rawValue),
           let action = Action(rawValue: saved) { return action }
        switch self {
        case .left2: return .spaceLeft
        case .right2: return .spaceRight
        case .left3, .right3: return .screenshot
        }
    }

    /// What to open, when the action is .open.
    var path: String? { UserDefaults.standard.string(forKey: rawValue + ".path") }

    var actionTitle: String {
        guard action == .open, let path else { return action.title }
        return "Open " + FileManager.default.displayName(atPath: path)
    }

    func choose(_ action: Action, path: String? = nil) {
        UserDefaults.standard.set(action.rawValue, forKey: rawValue)
        UserDefaults.standard.set(path, forKey: rawValue + ".path")
    }

    private static let unsureDB = 1.5      // too close to the threshold to pick a side

    /// Returns nil if the side is unclear and it matters which one it was.
    static func from(_ group: TapGroup, _ calibration: Calibration) -> Gesture? {
        let margin = group.level - calibration.threshold
        let (left, right): (Gesture, Gesture) = group.count == 3 ? (.left3, .right3)
                                                                 : (.left2, .right2)
        let same = left.action == right.action && left.path == right.path
        if abs(margin) < unsureDB && !same { return nil }
        return (margin > 0) == calibration.leftIsLouder ? left : right
    }
}
