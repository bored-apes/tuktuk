import CoreAudio
import Foundation

/// Listens to the Mac's built-in mic through Core Audio directly, which is the
/// cheapest way: no audio engine, and only about 12 wake-ups a second.
final class Microphone {
    var onTaps: (TapGroup) -> Void = { _ in }      // called on the main thread
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var watching = false
    private(set) var running = false

    @discardableResult
    func start() -> Bool {
        stop()
        guard let mic = Self.builtIn() else { return false }
        device = mic
        var rate = 48000.0
        Self.get(mic, kAudioDevicePropertyNominalSampleRate, &rate)
        var frames: UInt32 = 4096
        var address = Self.address(kAudioDevicePropertyBufferFrameSize)
        AudioObjectSetPropertyData(mic, &address, 0, nil, 4, &frames)

        let detector = Detector(sampleRate: rate)
        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, mic, nil) {
            [weak self] _, input, _, _, _ in
            let buffer = input.pointee.mBuffers      // samples are Float32
            guard let data = buffer.mData, buffer.mNumberChannels > 0 else { return }
            let channels = Int(buffer.mNumberChannels)
            detector.feed(data.assumingMemoryBound(to: Float.self),
                          frames: Int(buffer.mDataByteSize) / 4 / channels,
                          stride: channels) { group in
                DispatchQueue.main.async {
                    if let self, self.running { self.onTaps(group) }
                }
            }
        }
        guard status == noErr, AudioDeviceStart(mic, procID) == noErr else {
            stop()
            return false
        }
        running = true
        watchForChanges()
        return true
    }

    func stop() {
        running = false
        guard let procID else { return }
        AudioDeviceStop(device, procID)
        AudioDeviceDestroyIOProcID(device, procID)
        self.procID = nil
    }

    /// Restart if the sample rate changes or macOS restarts its audio system.
    private func watchForChanges() {
        if watching { return }
        watching = true
        let restart: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            if let self, self.running { self.start() }
        }
        var rate = Self.address(kAudioDevicePropertyNominalSampleRate)
        AudioObjectAddPropertyListenerBlock(device, &rate, .main, restart)
        var service = Self.address(kAudioHardwarePropertyServiceRestarted)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject),
                                            &service, .main, restart)
    }

    private static func builtIn() -> AudioObjectID? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr
        else { return nil }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / 4)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &devices) == noErr
        else { return nil }
        let candidates = devices.filter { device in
            var transport: UInt32 = 0, streams: UInt32 = 0
            get(device, kAudioDevicePropertyTransportType, &transport)
            var input = address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeInput)
            AudioObjectGetPropertyDataSize(device, &input, 0, nil, &streams)
            return transport == kAudioDeviceTransportTypeBuiltIn && streams > 0
        }
        // A plugged-in headset also counts as "built-in", so prefer the real one.
        return candidates.first { device in
            var uid: Unmanaged<CFString>?
            get(device, kAudioDevicePropertyDeviceUID, &uid)
            return uid?.takeRetainedValue() as String? == "BuiltInMicrophoneDevice"
        } ?? candidates.first
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal)
        -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T>(_ object: AudioObjectID,
                               _ selector: AudioObjectPropertySelector, _ value: inout T) {
        var where_ = address(selector), size = UInt32(MemoryLayout<T>.size)
        withUnsafeMutablePointer(to: &value) {
            _ = AudioObjectGetPropertyData(object, &where_, 0, nil, &size, $0)
        }
    }
}
