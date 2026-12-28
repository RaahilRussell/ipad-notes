import Foundation

/// The words being looked for, and where they are in a text.
public struct SearchWords: Sendable {
    let words: [Word]
    private let similar: Bool

    /// `similar` also takes words that are a letter or two off, because handwriting is sometimes misread.
    public init(_ query: String, similar: Bool = false) {
        words = SearchIndex.fold(query).split(whereSeparator: \.isWhitespace).map { Word(String($0)) }
        self.similar = similar
    }

    /// In order, without overlaps.
    public func ranges(in text: String) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = []
        for w in words {
            var from = text.startIndex
            while from < text.endIndex, let r = text.range(of: w.text, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], range: from..<text.endIndex), !r.isEmpty {
                found.append(r)
                from = r.upperBound
            }
        }
        if similar, words.contains(where: { $0.wrong > 0 }) {
            for t in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                let letters = Array(SearchIndex.fold(String(t)).unicodeScalars)
                if words.contains(where: { $0.isLike(letters) }) { found.append(t.startIndex..<t.endIndex) }
            }
        }
        return found.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { all, r in
            if let last = all.last, r.lowerBound < last.upperBound { all[all.count - 1] = last.lowerBound..<max(last.upperBound, r.upperBound) } else { all.append(r) }
        }
    }

    struct Word: Sendable {
        let text: String, bytes: [UInt8], letters: [Unicode.Scalar]
        /// How many letters may be wrong. None in short words and in anything with a number.
        let wrong: Int
        /// One bit for each letter used. Most other words can be ruled out by this alone.
        private let mask: UInt32, isPlain: Bool

        init(_ s: String) {
            text = s
            bytes = Array(s.utf8)
            letters = Array(s.unicodeScalars)
            let hasNumber = s.contains(where: \.isNumber)
            wrong = hasNumber || letters.count < 4 ? 0 : letters.count < 8 ? 1 : 2
            mask = bytes.reduce(0) { $0 | 1 &<< UInt32($1 & 31) }
            isPlain = bytes.allSatisfy { $0 < 128 }
        }

        func isLike(_ other: [Unicode.Scalar]) -> Bool {
            wrong > 0 && abs(other.count - letters.count) <= wrong && Self.distance(letters, other) <= wrong
        }

        /// The first word in folded text that is nearly this one.
        func like(in text: [UInt8]) -> String? {
            guard wrong > 0 else { return nil }
            return text.withUnsafeBufferPointer { t in
                var start = 0, used: UInt32 = 0, plain = true, i = -1
                while i < t.count {
                    i += 1
                    let b = i < t.count ? t[i] : 32
                    if (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b >= 128 {
                        used |= 1 &<< UInt32(b & 31)
                        if b >= 128 { plain = false }
                        continue
                    }
                    if i > start, let w = check(t[start..<i], used, plain) { return w }
                    start = i + 1
                    used = 0
                    plain = true
                }
                return nil
            }
        }
        private func check(_ t: Slice<UnsafeBufferPointer<UInt8>>, _ used: UInt32, _ plain: Bool) -> String? {
            if plain, isPlain {
                // One wrong letter changes at most two bits.
                guard abs(t.count - bytes.count) <= wrong, (used ^ mask).nonzeroBitCount <= 2 * wrong else { return nil }
                return isLike(t.map { Unicode.Scalar($0) }) ? String(decoding: t, as: UTF8.self) : nil
            }
            // Curly quotes and such are not part of the word.
            return String(decoding: t, as: UTF8.self).split { !$0.isLetter && !$0.isNumber }.first { isLike(Array($0.unicodeScalars)) }.map(String.init)
        }

        /// Letters to change, add or leave out to get from one word to the other.
        static func distance(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Int {
            var row = Array(0...b.count)
            for i in a.indices {
                var corner = row[0]
                row[0] = i + 1
                for j in b.indices {
                    let change = corner + (a[i] == b[j] ? 0 : 1)
                    corner = row[j + 1]
                    row[j + 1] = min(change, corner + 1, row[j] + 1)
                }
            }
            return row[b.count]
        }
    }
}

/// Going from one match to the next.
public enum SearchOrder {
    /// Line by line from the top, each from the left.
    public static func reading(_ all: [Rect]) -> [Rect] {
        var lines: [[Rect]] = []
        for r in all.sorted(by: { $0.center.y < $1.center.y }) {
            if let first = lines.last?.first, r.center.y - first.center.y < min(first.height, r.height) / 2 { lines[lines.count - 1].append(r) } else { lines.append([r]) }
        }
        return lines.flatMap { $0.sorted { $0.x < $1.x } }
    }
    /// The next page with a match, going round at the end. Nil if there is no such page.
    public static func page(from now: PageID, step: Int, order: [PageID], found: Set<PageID>) -> PageID? {
        guard let i = order.firstIndex(of: now) else { return nil }
        let n = order.count
        return (1...n).lazy.map { order[((i + step * $0) % n + n) % n] }.first(where: found.contains)
    }
}
