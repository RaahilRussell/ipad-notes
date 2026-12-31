import AVFoundation
import NotesCore

/// Turns sound into AAC, 64 kbps in mono, and saves it every few seconds. All of it happens on a queue of its own, one piece after another.
final class SoundWriter: @unchecked Sendable {
    /// Most sound a crash can lose: about 3 seconds.
    private static let framesInBit = 129
    private let queue = DispatchQueue(label: "notes.sound", qos: .userInitiated), store: DocumentStore
    private var about: Recording
    private let plain = AVAudioFormat(standardFormatWithSampleRate: AACFrames.rate, channels: 1)!
    private let encoder: AVAudioConverter, packed: AVAudioFormat
    private var toPlain: AVAudioConverter?
    /// Goes up at each pause. Sound from before it can still be on its way, and must not count as the start of what comes after.
    private var run = 0
    private var samples = 0, begins = true, frames = Data(), count = 0, number = 0
    /// Bits that could not be saved. They are tried again with the next one.
    private var unsaved: [(n: Int, data: Data)] = []
    private var aboutUnsaved = false
    /// About a minute. A shared folder can be busy for a while, and the sound waits in memory.
    private static let mostUnsaved = 20
    /// How many seconds there are, and how many bits are saved. Called on the queue.
    var told: (@Sendable (Double, Int) -> Void)?
    /// Saving did not work.
    var failed: (@Sendable () -> Void)?

    init(store: DocumentStore, about: Recording) throws {
        self.store = store
        self.about = about
        var d = AudioStreamBasicDescription(mSampleRate: AACFrames.rate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: UInt32(AACFrames.samples), mBytesPerFrame: 0, mChannelsPerFrame: 1, mBitsPerChannel: 0, mReserved: 0)
        guard let packed = AVAudioFormat(streamDescription: &d), let e = AVAudioConverter(from: plain, to: packed) else { throw SoundError.cannotEncode }
        e.bitRate = 64_000
        self.packed = packed
        encoder = e
    }

    private struct Carried<T>: @unchecked Sendable { let value: T }

    /// Safe from any thread. The buffer may be used again by the system afterwards.
    func add(_ b: AVAudioPCMBuffer, at date: Date, run: Int = 0) {
        guard b.frameLength > 0, let copy = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength) else { return }
        copy.frameLength = b.frameLength
        for (from, to) in zip(UnsafeMutableAudioBufferListPointer(b.mutableAudioBufferList), UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)) {
            if let f = from.mData, let t = to.mData { memcpy(t, f, Int(min(from.mDataByteSize, to.mDataByteSize))) }
        }
        let c = Carried(value: copy)
        queue.async { if run == self.run { self.take(c.value, date) } }
    }
    /// The next sound comes after a gap, with this number. What there is gets saved.
    func pause(next: Int) { queue.async { self.run = next; self.begins = true; self.saveBit() } }
    /// Everything is saved when this returns, or it is false.
    func finish() async -> Bool {
        for n in 0..<6 {
            // A shared folder can be busy for a moment.
            if n > 0 { try? await Task.sleep(for: .seconds(1)) }
            let isSaved = await withCheckedContinuation { c in
                queue.async {
                    if n == 0 { self.encode(nil) }
                    self.saveBit()
                    c.resume(returning: self.unsaved.isEmpty && !self.aboutUnsaved)
                }
            }
            if isSaved { return true }
        }
        return false
    }

    private func take(_ b: AVAudioPCMBuffer, _ date: Date) {
        if begins {
            begins = false
            about.starts.append(.init(date: date, at: Double(samples) / AACFrames.rate))
            aboutUnsaved = true
            saveAbout()
        }
        guard let p = plain(b) else { return }
        samples += Int(p.frameLength)
        encode(p)
        if count >= Self.framesInBit { saveBit() }
        told?(Double(samples) / AACFrames.rate, number - unsaved.count)
    }
    /// One channel at our rate, whatever the microphone gives.
    private func plain(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if b.format == plain { return b }
        if toPlain?.inputFormat != b.format {
            toPlain = AVAudioConverter(from: b.format, to: plain)
            toPlain?.downmix = b.format.channelCount > 1
        }
        guard let k = toPlain, let out = AVAudioPCMBuffer(pcmFormat: plain, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * AACFrames.rate / b.format.sampleRate) + 1024) else { return nil }
        var given = false
        let s = k.convert(to: out, error: nil) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return b
        }
        return s == .error || out.frameLength == 0 ? nil : out
    }
    /// Nil at the end, to get out what the encoder still holds.
    private func encode(_ b: AVAudioPCMBuffer?) {
        var given = false
        while true {
            let out = AVAudioCompressedBuffer(format: packed, packetCapacity: 16, maximumPacketSize: max(encoder.maximumOutputPacketSize, 1))
            let s = encoder.convert(to: out, error: nil) { _, status in
                if given || b == nil { status.pointee = b == nil ? .endOfStream : .noDataNow; return nil }
                given = true
                status.pointee = .haveData
                return b
            }
            for i in 0..<Int(out.packetCount) {
                guard let d = out.packetDescriptions?[i], d.mDataByteSize > 0 else { continue }
                frames += AACFrames.frame(Data(bytes: out.data + Int(d.mStartOffset), count: Int(d.mDataByteSize)))
                count += 1
            }
            if s != .haveData || out.packetCount == 0 { return }
        }
    }
    private func saveAbout() { if aboutUnsaved, (try? store.writeAbout(about)) != nil { aboutUnsaved = false } }
    private func saveBit() {
        saveAbout()
        if count > 0 {
            number += 1
            unsaved.append((number, frames))
            frames = Data()
            count = 0
        }
        while let b = unsaved.first {
            do { try store.writeBit(b.data, b.n, of: about.id); unsaved.removeFirst() } catch { if unsaved.count >= Self.mostUnsaved { failed?() }; return }
        }
    }
}
