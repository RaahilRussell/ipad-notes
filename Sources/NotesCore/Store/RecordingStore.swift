import Foundation

/// While recording, sound is saved every few seconds as a new small file in a working folder of the document:
///
///     recording/<recording>/about.json    its name, and when it began and went on
///     recording/<recording>/<n>.aac       a few seconds each
///
/// Now and then these are joined into one lasting file in `files`. Nothing already written is ever written again,
/// and after a crash, what is left here is taken in when the document is opened.
extension DocumentStore {
    private var working: String { "\(folder)/recording" }
    private func working(_ r: RecordingID) -> String { "\(working)/\(r)" }
    private func bit(_ r: RecordingID, _ n: Int) -> String { "\(working(r))/\(n).aac" }

    public func writeAbout(_ r: Recording) throws { try disk.swapIn(try Coding.file(r), at: working(r.id) + "/about.json") }
    /// Swapped in, so that a half-written one is never joined.
    public func writeBit(_ data: Data, _ n: Int, of r: RecordingID) throws { try disk.swapIn(data, at: bit(r, n)) }

    public func unfinishedRecordings() throws -> [RecordingID] { try disk.listIfPresent(working).compactMap { RecordingID($0) } }
    func recordingFiles() throws -> [String] { try unfinishedRecordings().flatMap { r in try disk.listIfPresent(working(r)).filter { !$0.hasSuffix(".new") }.map { "\(working(r))/\($0)" } } }
    /// Nil if it was lost or damaged. The sound still counts.
    func about(_ r: RecordingID) throws -> Recording? {
        try disk.readIfPresent(working(r) + "/about.json").flatMap { try? Coding.decode(Recording.self, $0) }
    }
    private func bits(_ r: RecordingID) throws -> [Int] {
        try disk.listIfPresent(working(r)).filter { $0.hasSuffix(".aac") }.compactMap { Int($0.dropLast(4)) }.sorted()
    }
    /// The next few minutes of sound that are not in a lasting file yet, joined.
    func joinedBits(_ r: RecordingID, after n: Int, limit: Int = 4_000_000) throws -> (sound: Data, seconds: Double, last: Int)? {
        var all = Data(), last = n
        for k in try bits(r) where k > n {
            if all.count > limit { break }
            // Only the last one can be cut off, by a crash.
            if let d = try disk.readIfPresent(bit(r, k)) { all += d.prefix(AACFrames.count(d).bytes) }
            last = k
        }
        guard last > n else { return nil }
        return (all, AACFrames.seconds(AACFrames.count(all).frames), last)
    }
    /// Call once the document's list, with the lasting files in it, is saved.
    func removeBits(_ r: RecordingID, through n: Int, all: Bool) throws {
        for k in try bits(r) where k <= n { try disk.remove(bit(r, k)) }
        guard all, try bits(r).isEmpty else { return }
        try disk.remove(working(r))
        if try disk.listIfPresent(working).isEmpty { try disk.remove(working) }
    }
}
