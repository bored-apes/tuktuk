// Reads raw 48 kHz Float32 files and prints the tap groups found in each.
import Foundation

for path in CommandLine.arguments.dropFirst() {
    let data = FileManager.default.contents(atPath: path)!
    let detector = Detector(sampleRate: 48000)
    var found: [String] = []
    data.withUnsafeBytes { raw in
        let samples = raw.bindMemory(to: Float.self)
        for start in stride(from: 0, to: samples.count, by: 4096) {
            detector.feed(samples.baseAddress! + start,
                          frames: min(4096, samples.count - start), stride: 1) {
                found.append(String(format: "%d:%.2f", $0.count, $0.level))
            }
        }
    }
    print(found.joined(separator: " "))
}
