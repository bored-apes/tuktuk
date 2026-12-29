import Foundation

/// Two or three quick taps. Only their loudness is kept, never the sound.
struct TapGroup {
    let count: Int
    let level: Double      // average loudness in dB
}

/// Finds taps in an audio stream. Same logic as ../detector.py.
/// Runs on the audio thread, so it does not allocate memory while listening.
final class Detector {
    private static let peakBlocks = 3          // a tap peaks within 15 ms
    private static let tailBlocks = (8, 12)    // and has died away by 40-60 ms
    private static let tailRatio = 0.35
    private static let minLevel = 0.002
    private static let noiseRatio = 6.0
    private static let gapBlocks = (18, 70)    // 0.09 to 0.35 s between taps
    private static let warmupBlocks = 100      // learn the room for 0.5 s
    private static let maxTaps = 3

    private let blockSize: Int                 // samples in 5 ms
    private let rateScale: Float               // same loudness at any sample rate
    private var last: Float = 0, blockLevel: Float = 0, filled = 0
    private var block = 0, noise = 0.0005
    private var candidate = -1, peak = 0.0, tail = 0.0
    private var count = 0, lastTap = 0, sumDB = 0.0

    init(sampleRate: Double) {
        blockSize = max(1, Int(sampleRate / 200))
        rateScale = Float(sampleRate / 48000)
    }

    func feed(_ samples: UnsafePointer<Float>, frames: Int, stride: Int,
              found: (TapGroup) -> Void) {
        for i in 0..<frames {
            // Sample differences remove low rumble and emphasise sharp clicks.
            let sample = samples[i * stride]
            blockLevel = max(blockLevel, abs(sample - last))
            last = sample
            filled += 1
            if filled == blockSize {
                if let group = endBlock(Double(blockLevel * rateScale)) { found(group) }
                blockLevel = 0
                filled = 0
            }
        }
    }

    private func endBlock(_ level: Double) -> TapGroup? {
        block += 1
        if block <= Self.warmupBlocks {
            noise += 0.05 * (level - noise)
            return nil
        }
        if candidate < 0 {
            if level > max(Self.minLevel, Self.noiseRatio * noise) {
                candidate = block
                peak = level
                tail = 0
                return nil
            }
            noise += 0.02 * (level - noise)
            // Too late for another tap, so the group is complete.
            return count > 0 && block - lastTap > Self.gapBlocks.1 ? finish() : nil
        }

        let age = block - candidate
        if age < Self.peakBlocks { peak = max(peak, level) }
        if age >= Self.tailBlocks.0 { tail = max(tail, level) }
        if age < Self.tailBlocks.1 { return nil }

        let start = candidate
        candidate = -1
        if tail > Self.tailRatio * peak {      // sustained sound, not a tap
            noise += 0.3 * (tail - noise)
            if count < 2 { count = 0; sumDB = 0 }
            return nil
        }
        if count > 0 && start - lastTap < Self.gapBlocks.0 { return nil }   // echo
        count += 1
        lastTap = start
        sumDB += 20 * log10(peak)
        return count == Self.maxTaps ? finish() : nil
    }

    private func finish() -> TapGroup? {
        defer { count = 0; sumDB = 0 }
        return count < 2 ? nil : TapGroup(count: count, level: sumDB / Double(count))
    }
}

/// The loudness that separates the two sides, learned by calibrating.
struct Calibration {
    let threshold: Double
    let leftIsLouder: Bool

    /// Returns nil if the sides are too similar to tell apart.
    init?(left: [Double], right: [Double]) {
        let l = Self.median(left), r = Self.median(right)
        leftIsLouder = l > r
        let (loud, soft) = l > r ? (left, right) : (right, left)
        let middle = (l + r) / 2
        let levels = (left + right).sorted()
        let cuts = zip(levels, levels.dropFirst()).map { ($0 + $1) / 2 } + [middle]
        func score(_ cut: Double) -> Int {
            loud.filter { $0 >= cut }.count + soft.filter { $0 < cut }.count
        }
        let best = cuts.map(score).max()!
        threshold = cuts.filter { score($0) == best }
            .min { abs($0 - middle) < abs($1 - middle) }!
        if abs(l - r) < 3 || Double(best) < 0.9 * Double(levels.count) { return nil }
    }

    init(threshold: Double, leftIsLouder: Bool) {
        self.threshold = threshold
        self.leftIsLouder = leftIsLouder
    }

    private static func median(_ values: [Double]) -> Double {
        let v = values.sorted(), n = v.count
        return n % 2 == 1 ? v[n / 2] : (v[n / 2 - 1] + v[n / 2]) / 2
    }
}
