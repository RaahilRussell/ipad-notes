import AVFoundation
import NotesCore
import Speech

/// Writes down speech with the system's own model. The sound never leaves the device.
@available(iOS 26, macOS 26, *)
enum Listener {
    enum Problem: Error { case language, model, sound }

    /// The person's languages in order, then English.
    static func language(_ wanted: [String] = Locale.preferredLanguages) async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        for l in wanted + ["en_US"] { if let s = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: l)) { return s } }
        return nil
    }
    /// `getting` is called while the system fetches the model for a language, which it does once. `done` is from 0 to 1.
    static func write(_ sound: AVAsset, language l: Locale, getting: @escaping @Sendable () -> Void = {}, done: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> Transcript {
        let t = SpeechTranscriber(locale: l, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        if await AssetInventory.status(forModules: [t]) != .installed, let ask = try await AssetInventory.assetInstallationRequest(supporting: [t]) {
            getting()
            do { try await ask.downloadAndInstall() } catch { try Task.checkCancellation(); throw Problem.model }
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw Problem.model }
        let a = SpeechAnalyzer(modules: [t]), length = try await sound.load(.duration).seconds
        let heard = Task {
            var words: [Transcript.Word] = []
            for try await r in t.results where r.isFinal {
                for run in r.text.runs {
                    let at = run.audioTimeRange ?? r.range
                    words.append(.init(at: at.start.seconds, end: at.end.seconds, text: String(r.text[run.range].characters)))
                }
                done(min(1, r.range.end.seconds / max(length, 0.1)))
            }
            return words
        }
        return try await withTaskCancellationHandler {
            do {
                if let end = try await a.analyzeSequence(Sound(asset: sound, format: format)) { try await a.finalizeAndFinish(through: end) } else { await a.cancelAndFinishNow() }
            } catch { heard.cancel(); await a.cancelAndFinishNow(); throw error }
            let words = try await heard.value
            // Stopped halfway, it must not count as the whole of it.
            try Task.checkCancellation()
            return Transcript(words: words, language: l.identifier)
        } onCancel: { Task { await a.cancelAndFinishNow() } }
    }

    /// Reads the sound a little at a time, as it is asked for, so the length does not matter.
    struct Sound: AsyncSequence, @unchecked Sendable {
        typealias Element = AnalyzerInput
        let asset: AVAsset, format: AVAudioFormat
        func makeAsyncIterator() -> Iterator { Iterator(asset: asset, format: format) }
        final class Iterator: AsyncIteratorProtocol {
            let asset: AVAsset, format: AVAudioFormat
            private var reader: AVAssetReader?, out: AVAssetReaderTrackOutput?, frames: Int64 = 0
            init(asset: AVAsset, format: AVAudioFormat) { self.asset = asset; self.format = format }
            func next() async throws -> AnalyzerInput? {
                if reader == nil {
                    guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw Problem.sound }
                    let r = try AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: track, outputSettings: format.settings)
                    o.alwaysCopiesSampleData = false
                    r.add(o)
                    guard r.startReading() else { throw r.error ?? Problem.sound }
                    (reader, out) = (r, o)
                }
                try Task.checkCancellation()
                while let s = out?.copyNextSampleBuffer() {
                    let n = AVAudioFrameCount(CMSampleBufferGetNumSamples(s))
                    guard n > 0, let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n) else { continue }
                    b.frameLength = n
                    guard CMSampleBufferCopyPCMDataIntoAudioBufferList(s, at: 0, frameCount: Int32(n), into: b.mutableAudioBufferList) == noErr else { continue }
                    // Counted in samples, because times rounded on their own can overlap a little, and that is refused.
                    let rate = format.sampleRate, there = Int64((CMSampleBufferGetPresentationTimeStamp(s).seconds * rate).rounded())
                    let at = there > frames + Int64(rate / 50) ? there : frames
                    frames = at + Int64(n)
                    return AnalyzerInput(buffer: b, bufferStartTime: CMTime(value: at, timescale: CMTimeScale(rate)))
                }
                if reader?.status == .failed { throw reader?.error ?? Problem.sound }
                return nil
            }
        }
    }
}
