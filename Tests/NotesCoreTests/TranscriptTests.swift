import Foundation
import Testing
@testable import NotesCore

@Suite struct TranscriptTests {
    private func words(_ s: String, from: Double, each: Double = 0.4) -> [Transcript.Word] {
        s.split(separator: " ").enumerated().map { .init(at: from + Double($0) * each, end: from + Double($0 + 1) * each, text: String($1)) }
    }
    @Test func linesEndAtSentencesPausesAndLength() {
        let t = Transcript(words: words("Water is split , and oxygen is released .", from: 0) + words("Then the cycle", from: 4) + words("starts again", from: 9))
        #expect(t.lines.map(\.text) == ["Water is split, and oxygen is released.", "Then the cycle", "starts again"])
        #expect(t.lines.map(\.at) == [0, 4, 9])
        let long = Transcript(words: words(Array(repeating: "word", count: 200).joined(separator: " "), from: 0))
        #expect(long.lines.count >= 5 && long.lines.allSatisfy { $0.end - $0.at < 16 })
        #expect(Transcript(words: [.init(at: 0, end: 1, text: " ")]).lines.isEmpty)
        #expect(Transcript(words: [.init(at: .nan, end: 1, text: "a"), .init(at: 1, end: 2, text: "b")]).lines.map(\.text) == ["b"])
    }
    @Test func placesAndSearch() {
        let t = Transcript(lines: [.init(at: 1, end: 2, text: "Café au lait"), .init(at: 5, end: 6, text: "The exam is Tuesday")])
        #expect(t.line(at: 0.5) == nil && t.line(at: 1) == 0 && t.line(at: 4) == 0 && t.line(at: 99) == 1)
        #expect(t.matches("cafe") == [0] && t.matches("tuesday EXAM") == [1] && t.matches("exam cafe").isEmpty && t.matches(" ") == [0, 1])
    }
    @Test func recordingsFromBeforeStillOpen() throws {
        let old = #"{"id":"\#(RecordingID())","name":"A","starts":[],"pieces":[]}"#
        #expect(try JSONDecoder().decode(Recording.self, from: Data(old.utf8)).transcript == nil)
    }
}
