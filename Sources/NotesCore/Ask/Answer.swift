import Foundation

/// A copied answer, taken apart. Whatever is not understood stays as plain words, so nothing is lost.
/// It can only ever become text: nothing in it chooses what the app does.
public struct Answer: Hashable, Sendable {
    public enum Block: Hashable, Sendable {
        case title(String), heading(String), text(String), bullet(String, level: Int), math(String), code(String)
    }
    public private(set) var blocks: [Block] = []
    public var isEmpty: Bool { blocks.isEmpty }
    /// It has the layout that Summarize asks for.
    public var hasTitle: Bool { blocks.contains { if case .title = $0 { true } else { false } } }
    /// Longer than any answer, so probably something else was copied.
    public static let longest = 60_000

    public init(_ copied: String) {
        var lines = copied.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{2028}", with: "\n").components(separatedBy: "\n")[...]
        // Ends that were looked for up to the last line and are not there, so that they are looked for only once.
        var missing: Set<String> = []
        var isWrapped = false
        while let line = lines.popFirst() {
            let s = line.trimmingCharacters(in: .whitespaces)
            if s.isEmpty { continue }
            if s.hasPrefix("```") || s.hasPrefix("~~~"), case let name = s.drop(while: { $0 == "`" || $0 == "~" }), name.allSatisfy({ !$0.isWhitespace && $0 != "`" }) {
                // Around the layout we asked for, the fence says nothing. Around a program, spaces and signs count.
                let language = name.lowercased(), mark = s.prefix(3)
                // The end of one that was opened around the layout.
                if language.isEmpty, isWrapped { isWrapped = false; continue }
                if ["markdown", "md", "latex", "tex"].contains(language) { isWrapped = true; continue }
                if ["", "text", "txt", "plaintext", "plain"].contains(language) {
                    // Without a name it is the layout only if it has a title and a heading, a point or an equation. A program can start with a #, too.
                    let end = lines.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix(mark) }
                    let inside = (end.map { lines[..<$0] } ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    guard end != nil else { continue }
                    if inside.first?.hasPrefix("# ") == true, inside.contains(where: { $0.hasPrefix("## ") || $0.hasPrefix("- ") || $0 == "$$" }) { isWrapped = true; continue }
                }
                var body: [String] = []
                while let l = lines.popFirst() { if l.trimmingCharacters(in: .whitespaces).hasPrefix(s.prefix(3)) { break }; body.append(l) }
                if !body.isEmpty { blocks.append(.code(body.joined(separator: "\n"))) }
                continue
            }
            if let (open, close) = [("$$", "$$"), ("\\[", "\\]")].first(where: { s.hasPrefix($0.0) }) {
                var body = String(s.dropFirst(2)), rest = lines, isWhole = body.contains(close)
                if !isWhole, !missing.contains(close) {
                    while !isWhole, let l = rest.popFirst() { body += " " + l.trimmingCharacters(in: .whitespaces); isWhole = l.contains(close) }
                    if !isWhole { missing.insert(close) }
                }
                // Without an end it is not an equation, and the lines after it are read as usual.
                if let end = body.range(of: close) {
                    lines = rest
                    add(math: String(body[..<end.lowerBound]))
                    let after = body[end.upperBound...].trimmingCharacters(in: .whitespaces)
                    if !after.isEmpty { blocks.append(.text(Self.plain(after))) }
                } else { let t = s.dropFirst(open.count).trimmingCharacters(in: .whitespaces); if !t.isEmpty { blocks.append(.text(t)) } }
                continue
            }
            let marks = s.prefix { $0 == "#" }.count
            if (1...6).contains(marks), s.dropFirst(marks).first == " " {
                let t = Self.plain(s.dropFirst(marks).trimmingCharacters(in: .whitespaces))
                if !t.isEmpty { blocks.append(marks == 1 && !hasTitle ? .title(t) : .heading(t)) }
                continue
            }
            // A line across, as in "---".
            if s.count >= 3, Set(s).count == 1, "-*_".contains(s.first!) { continue }
            if let first = s.first, "-*•".contains(first), s.dropFirst().first?.isWhitespace == true {
                let indent = line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
                let t = Self.plain(s.dropFirst().trimmingCharacters(in: .whitespaces))
                if !t.isEmpty { blocks.append(.bullet(t, level: min(indent / 2, 3))) }
                continue
            }
            if Self.isMath(s) { add(math: Self.bare(s)) } else { blocks.append(.text(Self.plain(s))) }
        }
    }
    private mutating func add(math s: String) {
        let s = s.trimmingCharacters(in: .whitespaces)
        if !s.isEmpty { blocks.append(.math(PlainMath.text(s) ?? s)) }
    }

    /// A line that is only an equation: between dollar signs or brackets, or LaTeX without words around it.
    private static func isMath(_ s: String) -> Bool {
        if s.hasPrefix("$"), s.hasSuffix("$"), s.count > 2 { return !s.dropFirst().dropLast().contains("$") }
        if s.hasPrefix("\\("), s.hasSuffix("\\)") { return !s.dropFirst(2).dropLast(2).contains("\\(") }
        guard s.contains("\\"), !s.contains("$"), !s.contains("\\("), PlainMath.text(s) != nil else { return false }
        return !bare(s).split(whereSeparator: { !$0.isLetter && $0 != "\\" }).contains { !$0.contains("\\") && $0.count > 3 }
    }
    private static func bare(_ s: String) -> String {
        if s.hasPrefix("$"), s.hasSuffix("$"), s.count > 2 { return String(s.dropFirst().dropLast()) }
        if s.hasPrefix("\\("), s.hasSuffix("\\)") { return String(s.dropFirst(2).dropLast(2)) }
        return s
    }

    /// Words without the signs for bold, code and links, and with small equations made readable.
    static func plain(_ s: String) -> String {
        var out = "", rest = Substring(s), hasEnd = true
        // Bold begins and ends at the edge of a word, so 2**3 and __init__ stay as they are.
        func isWord(_ c: Character?) -> Bool { c.map { $0.isLetter || $0.isNumber } ?? false }
        while let c = rest.first {
            if hasEnd, rest.hasPrefix("\\("), case let found = rest.range(of: "\\)"), found == nil { hasEnd = false }
            if hasEnd, rest.hasPrefix("\\("), let end = rest.range(of: "\\)") {
                let m = String(rest[rest.index(rest.startIndex, offsetBy: 2)..<end.lowerBound])
                out += PlainMath.text(m) ?? m
                rest = rest[end.upperBound...]
            } else if c == "$", !isWord(out.last), let (m, after) = dollars(rest) {
                out += PlainMath.text(m) ?? m
                rest = after
            } else if c == "`", let end = rest.dropFirst().firstIndex(of: "`") {
                out += rest[rest.index(after: rest.startIndex)..<end]
                rest = rest[rest.index(after: end)...]
            } else if let mark = ["**", "__"].first(where: rest.hasPrefix), !isWord(out.last), let end = rest.dropFirst(2).range(of: mark), end.lowerBound > rest.index(rest.startIndex, offsetBy: 2),
                      rest.dropFirst(2).first?.isWhitespace == false, !isWord(rest[end.upperBound...].first), mark == "**" || rest[rest.index(rest.startIndex, offsetBy: 2)..<end.lowerBound].contains(" ") || !rest[end.upperBound...].hasPrefix("(") {
                out += plain(String(rest[rest.index(rest.startIndex, offsetBy: 2)..<end.lowerBound]))
                rest = rest[end.upperBound...]
            } else if c == "[", let link = rest.prefixMatch(of: /\[([^\[\]]+)\]\((https?:\/\/[^\s()]+)\)/) {
                out += String(link.1) + " (" + String(link.2) + ")"
                rest = rest[link.range.upperBound...]
            } else {
                out.append(c)
                rest = rest.dropFirst()
            }
        }
        return out
    }
    /// "$x$" is math, and "$5 and $10" is money: no space inside the signs, and no number right after them.
    private static func dollars(_ s: Substring) -> (String, Substring)? {
        let inside = s.dropFirst()
        guard let first = inside.first, !first.isWhitespace, first != "$", let end = inside.firstIndex(of: "$") else { return nil }
        let after = inside[inside.index(after: end)...], body = inside[..<end]
        guard body.last?.isWhitespace == false, after.first?.isNumber != true else { return nil }
        // "$5, you have US$" is two sums of money with words between them.
        if !body.contains(where: { "\\^_=+".contains($0) }), body.split(whereSeparator: { !$0.isLetter }).contains(where: { $0.count > 2 }) { return nil }
        return (String(body), after)
    }
}
