/// One LaTeX token, such as `\frac`, `{` or `5`, and how sure the reader is of it, from 0 to 1.
public struct InkToken: Hashable, Sendable {
    public var latex: String, confidence: Double
    public init(_ latex: String, _ confidence: Double) { self.latex = latex; self.confidence = confidence }
}

/// One way to read some strokes.
public struct InkReading: Hashable, Sendable {
    public var tokens: [InkToken]
    /// The log of the chance of the whole reading, so readings can be compared.
    public var score: Double
    /// False if the reader ran out of steps before the end.
    public var isFinished: Bool
    public init(_ tokens: [InkToken], score: Double, isFinished: Bool = true) {
        self.tokens = tokens; self.score = score; self.isFinished = isFinished
    }
    public var latex: String { LatexTokens.join(tokens.map(\.latex)) }
}

/// Reads the strokes of one line. Best reading first; none if there is nothing to read.
/// It can take tens of milliseconds, so it is never called on the main thread.
public protocol InkReader: Sendable {
    func read(_ strokes: [InkStroke]) throws -> [InkReading]
}

public enum LatexTokens {
    static func isLetter(_ c: Character) -> Bool { c.isASCII && c.isLetter }
    static func isCommand(_ t: String) -> Bool { t.first == "\\" && t.count > 1 && t.dropFirst().allSatisfy(isLetter) }

    /// A command, an escaped character, or any other single character.
    public static func split(_ latex: String) -> [String] {
        let s = Array(latex)
        var out: [String] = [], i = 0
        while i < s.count {
            var end = i + 1
            if s[i].isWhitespace { i = end; continue }
            if s[i] == "\\", end < s.count {
                if isLetter(s[end]) { while end < s.count, isLetter(s[end]) { end += 1 } } else { end += 1 }
            }
            out.append(String(s[i..<end]))
            i = end
        }
        return out
    }
    /// A command followed by a letter keeps a space, so `\pi x` does not become `\pix`.
    public static func join(_ tokens: [String]) -> String {
        var out = "", afterCommand = false
        for t in tokens {
            if afterCommand, let c = t.first, isLetter(c) { out += " " }
            out += t
            afterCommand = isCommand(t)
        }
        return out
    }
}
