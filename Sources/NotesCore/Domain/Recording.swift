import Foundation

public enum RecordingKind {}
public typealias RecordingID = ID<RecordingKind>

/// Sound recorded while writing. Its files are in the document's list of files, so they are copied, kept and removed like pictures.
public struct Recording: Hashable, Codable, Sendable, Identifiable {
    /// A part of the sound, in a file of its own that never changes again.
    public struct Piece: Hashable, Codable, Sendable {
        public var file: FileID, seconds: Double
        /// The last bit from the working folder that is in this piece.
        public var last: Int
        /// Frames at its start that are also the end of the piece before. They are not in `seconds`.
        /// A player loses the end of what a file holds, so without them there would be a short hole between two pieces.
        public var lead: Int?
        public init(file: FileID, seconds: Double, last: Int, lead: Int? = nil) { self.file = file; self.seconds = seconds; self.last = last; self.lead = lead }
    }
    /// Recording began, or went on after a pause: when, and how much sound there was by then.
    public struct Start: Hashable, Codable, Sendable {
        public var date: Date, at: Double
        public init(date: Date, at: Double) { self.date = date; self.at = at }
    }
    public var id = RecordingID(), name: String, starts: [Start], pieces: [Piece]
    /// What was said, in a file of its own. Nil until it has been written down.
    public var transcript: FileID?
    public init(id: RecordingID = RecordingID(), name: String, starts: [Start] = [], pieces: [Piece] = []) {
        self.id = id; self.name = name; self.starts = starts; self.pieces = pieces
    }
    public var seconds: Double { pieces.reduce(0) { $0 + $1.seconds } }
    public var date: Date? { starts.first?.date }

    /// The place in the sound for something written at `date`. What was written in a pause belongs to its end.
    /// Nil if it was written before the recording or after it.
    public func time(of date: Date) -> Double? {
        // Dates in saved ink are rounded a little.
        let slack = 0.05
        guard let i = starts.lastIndex(where: { $0.date <= date.addingTimeInterval(slack) }) else { return nil }
        let s = starts[i], t = s.at + max(0, date.timeIntervalSince(s.date))
        if i + 1 < starts.count { return min(t, starts[i + 1].at) }
        return t <= seconds + slack ? min(t, seconds) : nil
    }
}

/// Goes to the page that was being written on, unless the person has gone somewhere else.
public struct PageFollower: Hashable, Sendable {
    public struct Written: Hashable, Sendable {
        public var at: Double, page: PageID
        public init(at: Double, page: PageID) { self.at = at; self.page = page }
    }
    /// In the order of the sound.
    private var list: [Written] = []
    /// Where the sound last wanted to be. Nil: go there whatever page is shown.
    private var last: PageID?
    public init() {}

    public mutating func set(_ all: [Written]) { list = all.sorted { $0.at < $1.at } }
    /// The person chose a place in the sound, so the page follows again.
    public mutating func chosen() { last = nil }
    public func page(at t: Double) -> PageID? {
        var a = 0, b = list.count
        while a < b { let m = (a + b) / 2; if list[m].at <= t { a = m + 1 } else { b = m } }
        return a > 0 ? list[a - 1].page : nil
    }
    /// The page to turn to now, if any. `isShown` says whether a page can be seen already.
    public mutating func next(at t: Double, isShown: (PageID) -> Bool) -> PageID? {
        guard let p = page(at: t), p != last else { return nil }
        // The page before is no longer there: the person has turned away.
        if let last, !isShown(last), !isShown(p) { return nil }
        last = p
        return isShown(p) ? nil : p
    }
}

/// AAC sound as a row of small frames, each with its own header. Any run of whole frames can be played, so nothing has to be finished to be safe.
public enum AACFrames {
    public static let rate = 44_100.0, samples = 1024, header = 7
    /// One frame of mono AAC-LC at 44.1 kHz.
    public static func frame(_ body: Data) -> Data {
        let n = body.count + header
        return Data([0xFF, 0xF1, 0x50, 0x40 | UInt8(n >> 11 & 3), UInt8(n >> 3 & 255), UInt8(n & 7) << 5 | 0x1F, 0xFC]) + body
    }
    /// How many whole frames there are, and how many bytes they take. What comes after that is damaged or cut off.
    public static func count(_ d: Data) -> (frames: Int, bytes: Int) {
        d.withUnsafeBytes { b in
            var i = 0, n = 0
            while i + header <= b.count, b[i] == 0xFF, b[i + 1] & 0xF0 == 0xF0 {
                let size = size(b[i + 3], b[i + 4], b[i + 5])
                guard size > header, i + size <= b.count else { break }
                i += size
                n += 1
            }
            return (n, i)
        }
    }
    /// The last few frames.
    public static func end(_ d: Data, _ n: Int) -> (sound: Data, frames: Int) {
        let d = Data(d), all = count(d), keep = min(n, all.frames)
        var i = 0
        for _ in 0..<(all.frames - keep) { i += size(d[i + 3], d[i + 4], d[i + 5]) }
        return (d.subdata(in: i..<all.bytes), keep)
    }
    private static func size(_ a: UInt8, _ b: UInt8, _ c: UInt8) -> Int { Int(a & 3) << 11 | Int(b) << 3 | Int(c) >> 5 }
    public static func seconds(_ frames: Int) -> Double { Double(frames * samples) / rate }
}
