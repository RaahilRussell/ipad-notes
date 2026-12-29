import AVFoundation

/// Where the sound comes from: the microphone, or a made-up tone in tests.
protocol SoundSource: AnyObject {
    /// Asks the first time. False if it was refused.
    func mayRecord() async -> Bool
    /// `sound` is called on a thread of the system's, with the moment the sound began.
    func start(_ sound: @escaping @Sendable (AVAudioPCMBuffer, Date) -> Void) throws
    func stop()
    /// Recording is over, so other apps may play again.
    func letGo()
    /// The microphone is another one now, and has to be started again.
    var changed: (@Sendable () -> Void)? { get set }
}

enum SoundError: Error { case noMicrophone, cannotEncode }

final class Microphone: SoundSource {
    private var engine: AVAudioEngine?, watch: NSObjectProtocol?
    var changed: (@Sendable () -> Void)?

    func mayRecord() async -> Bool { await AVAudioApplication.requestRecordPermission() }
    func start(_ sound: @escaping @Sendable (AVAudioPCMBuffer, Date) -> Void) throws {
        stop()
        let s = AVAudioSession.sharedInstance()
        // Without the microphone of Bluetooth headphones: it sounds like a phone call, and the iPad's own hears the room better.
        try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try? s.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try s.setActive(true)
        // A new one each time, because an old one can keep the format of a microphone that is gone.
        let e = AVAudioEngine(), f = e.inputNode.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { throw SoundError.noMicrophone }
        e.inputNode.installTap(onBus: 0, bufferSize: 4096, format: f) { b, _ in sound(b, Date() - Double(b.frameLength) / f.sampleRate) }
        e.prepare()
        try e.start()
        engine = e
        watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in self?.changed?() }
    }
    func stop() {
        if let watch { NotificationCenter.default.removeObserver(watch) }
        watch = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
    func letGo() { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
}

/// A quiet tone, higher every second. Tests use it, so they never listen to a real room.
final class ToneSource: SoundSource {
    private var timer: DispatchSourceTimer?, n = 0
    var changed: (@Sendable () -> Void)?, isAllowed = true, isBroken = false
    let rate: Double
    init(rate: Double = 48_000) { self.rate = rate }

    func mayRecord() async -> Bool { isAllowed }
    func start(_ sound: @escaping @Sendable (AVAudioPCMBuffer, Date) -> Void) throws {
        stop()
        if isBroken { throw SoundError.noMicrophone }
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated)), count = Int(rate / 10), rate = rate
        t.schedule(deadline: .now() + 0.1, repeating: 0.1)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            let b = Self.tone(from: self.n, count: count, rate: rate)
            self.n += count
            sound(b, Date() - 0.1)
        }
        timer = t
        t.resume()
    }
    func stop() { timer?.cancel(); timer = nil }
    func letGo() {}
    static func tone(from n: Int, count: Int, rate: Double) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!, frameCapacity: AVAudioFrameCount(count))!
        b.frameLength = AVAudioFrameCount(count)
        for i in 0..<count { let t = Double(n + i) / rate; b.floatChannelData![0][i] = Float(0.1 * sin(2 * .pi * (300 + 50 * Double(Int(t) % 20)) * t)) }
        return b
    }
}
