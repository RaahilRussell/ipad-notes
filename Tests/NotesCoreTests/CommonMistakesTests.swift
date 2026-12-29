import Testing
@testable import NotesCore

@Suite struct CommonMistakesTests {
    @Test func onlyWhatIsSureIsCorrected() {
        #expect(CommonMistakes.all.count > 150 && CommonMistakes.all.allSatisfy { $0 != $1 })
        #expect(CommonMistakes.sure("teh", guesses: []) == "the" && CommonMistakes.sure("Recieve", guesses: []) == "Receive")
        #expect(CommonMistakes.sure("gadren", guesses: ["garden"]) == "garden")
        #expect(CommonMistakes.sure("runing", guesses: ["running", "ruining"]) == nil)
        #expect(CommonMistakes.sure("litttle", guesses: ["little"]) == "little")
        // One changed letter may be the reader's mistake. A capital may be a name. The ink may say the right word.
        #expect(CommonMistakes.sure("gardan", guesses: ["garden"]) == nil)
        #expect(CommonMistakes.sure("Gadren", guesses: ["Garden"]) == nil)
        #expect(CommonMistakes.sure("recieve", guesses: [], others: ["receive"]) == nil)
        #expect(CommonMistakes.distance("ab", "ba") == 1 && CommonMistakes.distance("", "abc") == 3 && CommonMistakes.distance("cat", "cart") == 1)
    }
}
