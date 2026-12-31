import Foundation

/// What was said in a recording, line by line. It only adds to the sound, so losing it loses nothing.
public struct Transcript: Hashable, Codable, Sendable {
    public struct Line: Hashable, Codable, Sendable {
        /// Seconds from the start of the recording.
        public var at: Double, end: Double, text: String
        public init(at: Double, end: Double, text: String) { self.at = at; self.end = end; self.text = text }
    }
    /// A few words that were heard together.
    public typealias Word = Line
    public var lines: [Line], language: String?
    public init(lines: [Line] = [], language: String? = nil) { self.lines = lines; self.language = language }

    /// Makes lines that are short enough to find a place in: up to the end of a sentence, a pause, or about 15 seconds.
    public init(words: [Word], language: String? = nil) {
        var all: [Line] = []
        for w in words {
            let t = w.text.trimmingCharacters(in: .whitespacesAndNewlines)
            // A time that is not a number could not be saved.
            guard !t.isEmpty, w.at.isFinite, w.end.isFinite else { continue }
            if let l = all.last, w.at - l.end < 1.5, !(l.text.last.map { ".?!".contains($0) } ?? false && l.end - l.at > 2), l.end - l.at < 15 {
                // Punctuation can come on its own.
                all[all.count - 1].text += (t.first.map { ".,?!;:".contains($0) } ?? false ? "" : " ") + t
                all[all.count - 1].end = max(l.end, w.end)
            } else { all.append(Line(at: w.at, end: max(w.at, w.end), text: t)) }
        }
        self.init(lines: all, language: language)
    }
    /// The line that is being said at `t`, or was said last.
    public func line(at t: Double) -> Int? { lines.lastIndex { $0.at <= t + 0.05 } }
    /// Lines with all the words in them, without looking at capitals or accents.
    public func matches(_ search: String) -> [Int] {
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return Array(lines.indices) }
        return lines.indices.filter { i in words.allSatisfy { lines[i].text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
    }
    public var text: String { lines.map(\.text).joined(separator: "\n") }
}
