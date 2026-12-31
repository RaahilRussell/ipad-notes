/// Notes mix words and sums, as in "Total 5 + 5 =". This takes the words off the front, so that the sum alone is read.
struct WordsBefore {
    /// A quick look at a reading of the whole line, so that a plain sum is not read twice.
    static func mayBe(in readings: [InkReading]) -> Bool {
        (readings.first?.tokens.filter { LatexSource.isLetter($0.latex) }.count ?? 0) > 2
    }
    /// The line without its words, or nil if it does not start with words that have a wide space after them.
    static func removed(from line: InkLine, _ strokes: [InkStroke], known: Set<String>, read: ([StrokeID]) throws -> [InkReading]) rethrows -> InkLine? {
        let h = line.size, mine = Set(line.strokes), sign = Set(line.sign)
        let marks = strokes.enumerated().compactMap { InkMark($1, order: $0) }
        guard let end = marks.filter({ sign.contains($0.id) }).map(\.box.x).min() else { return nil }
        var ink = marks.filter { mine.contains($0.id) && !sign.contains($0.id) && $0.box.center.x < end }
        guard var left = ink.map(\.box.x).min() else { return nil }
        // Words further along the row.
        let row = marks.filter { !mine.contains($0.id) && $0.box.y < line.middle + h * 0.4 && $0.box.maxY > line.middle - h * 0.4 && $0.box.height < h * 2.6 }
        for m in row.sorted(by: { $0.box.maxX > $1.box.maxX }) where m.box.maxX < left + h * 0.3 && m.box.maxX > left - h * 3 {
            ink.append(m); left = min(left, m.box.x)
        }
        // One part for each word, or for each piece of the sum.
        var parts: [[InkMark]] = [], edge = -Double.infinity
        for m in ink.sorted(by: { $0.box.x < $1.box.x }) {
            if m.box.x - edge > h * 0.35 { parts.append([m]) } else { parts[parts.count - 1].append(m) }
            edge = max(edge, m.box.maxX)
        }
        var words = 0, hasLongWord = false
        while words < parts.count, let letters = letters(try read(parts[words].sorted { $0.order < $1.order }.map(\.id)), known) {
            words += 1
            if letters > 2 { hasLongWord = true }
        }
        guard hasLongWord, words < parts.count else { return nil }
        // "abc - 5 =" goes on from what is before it, so that was not only words.
        guard let first = parts[words].min(by: { $0.box.x < $1.box.x }), !first.isLevel else { return nil }

        let gone = Set(parts[..<words].joined().map(\.id))
        var out = line
        out.strokes.removeAll { gone.contains($0) }
        out.loose.removeAll { gone.contains($0) }
        out.maybeLabel.removeAll { gone.contains($0) }
        let boxes = marks.filter { m in out.strokes.contains(m.id) }.map(\.box)
        out.frame = boxes.dropFirst().reduce(boxes[0]) { $0.union($1) }
        return out
    }

    /// Words that change what the sum means, so it is not answered without them.
    private static let counts: Set<String> = ["pi", "e", "half", "third", "quarter", "twice", "double", "triple", "minus", "plus", "times", "over", "by", "square", "squared", "cube", "cubed", "root", "negative", "not"]
    /// How many letters a word has. Nil if this may be math.
    private static func letters(_ readings: [InkReading], _ known: Set<String>) -> Int? {
        guard let best = readings.first, best.isFinished else { return nil }
        let tokens = best.tokens.map(\.latex).filter { !["{", "}", "_", "^", ".", ",", ":"].contains($0) }
        let word = tokens.filter(LatexSource.isLetter).joined()
        guard !tokens.isEmpty, word.count == tokens.count, !known.contains(word), !counts.contains(word.lowercased()), UnitName(rawValue: word) == nil,
              LatexSource.functions[word] == nil, !LatexSource.unsupported.contains(word) else { return nil }
        return word.count
    }
}
