import Foundation

extension DocumentSession {
    public var recordings: [Recording] { editor.recordings }
    public func renameRecording(_ r: RecordingID, _ name: String) {
        guard var x = recordings.first(where: { $0.id == r }), x.name != name else { return }
        x.name = name
        change { $0.setRecording(x) }
    }
    /// Its files go when the document is closed, unless an earlier version still has it.
    public func removeRecording(_ r: RecordingID) { change { $0.removeRecording(r) } }

    /// Keeps what was said beside the sound. False if it could not be kept; the sound is as it was.
    @discardableResult public func setTranscript(_ t: Transcript, of r: RecordingID) async -> Bool {
        guard !isReadOnly, recordings.contains(where: { $0.id == r }), let d = try? Coding.file(t), let f = await addFile(d, type: "json", name: "Transcript") else { return false }
        // It may have been renamed or deleted meanwhile.
        guard var x = recordings.first(where: { $0.id == r }) else { change { $0.removeFile(f.id) }; return false }
        let old = x.transcript
        x.transcript = f.id
        change { e in e.setRecording(x); if let old { e.removeFile(old) } }
        return true
    }
    /// Nil if there is none, or it cannot be read.
    public func transcript(of r: Recording) async -> Transcript? {
        guard let id = r.transcript, let f = editor.files.first(where: { $0.id == id }) else { return nil }
        let store = store
        return await Task.detached { (try? store.readFile(f)).flatMap { try? Coding.decode(Transcript.self, $0) } }.value
    }

    /// Puts the sound saved so far into the document. `isOver` when nothing more will come.
    /// Call it for one recording at a time. False if something is not on disk yet; nothing is lost then, and it can be tried again.
    @discardableResult public func takeIn(_ r: RecordingID, isOver: Bool) async -> Bool {
        guard !isReadOnly else { return false }
        let store = store
        do {
            let about = try await Task.detached { try store.about(r) }.value
            while true {
                let last = recordings.first { $0.id == r }?.pieces.last?.last ?? 0
                guard let new = try await Task.detached(operation: { try store.joinedBits(r, after: last) }).value else { break }
                guard new.seconds > 0 else { if isOver { break } else { return true } }
                let before = recordings.first { $0.id == r }?.pieces.last.flatMap { p in editor.files.first { $0.id == p.file } }
                let lead = await Task.detached { before.flatMap { try? store.readFile($0) }.map { AACFrames.end($0, 3) } }.value
                guard let f = await addFile((lead?.sound ?? Data()) + new.sound, type: "aac", name: "Recording") else { return false }
                var x = recordings.first { $0.id == r } ?? Recording(id: r, name: about?.name ?? "Recovered recording")
                x.starts = about?.starts ?? x.starts
                x.pieces.append(.init(file: f.id, seconds: new.seconds, last: new.last, lead: lead?.frames))
                // What was written down before lacks this part.
                let old = x.transcript
                x.transcript = nil
                change { e in e.setRecording(x); if let old { e.removeFile(old) } }
                if !isOver { break }
            }
            if let about, var x = recordings.first(where: { $0.id == r }), x.starts != about.starts { x.starts = about.starts; change { $0.setRecording(x) } }
            // Only what is safely in the list may leave the working folder.
            guard await save() else { return false }
            let last = recordings.first { $0.id == r }?.pieces.last?.last ?? (isOver ? .max : 0)
            try await Task.detached { try store.removeBits(r, through: last, all: isOver) }.value
            return true
        } catch { return false }
    }
    /// Recordings that were going on when the app was stopped. Returns how many were found.
    public func rescueRecordings(except live: RecordingID?) async -> Int {
        guard !isReadOnly else { return 0 }
        let store = store
        var n = 0
        for r in (try? await Task.detached(operation: { try store.unfinishedRecordings() }).value) ?? [] where r != live {
            let had = recordings.first { $0.id == r }?.seconds ?? 0
            _ = await takeIn(r, isOver: true)
            if recordings.first(where: { $0.id == r })?.seconds ?? 0 > had { n += 1 }
        }
        return n
    }
}
