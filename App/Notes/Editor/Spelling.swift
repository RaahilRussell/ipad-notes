import NotesCore
import PencilKit
import UIKit
import Vision

/// A handwritten word that is probably misspelled.
struct Misspelled: Hashable {
    var word: String, guesses: [String]
    /// The right word, if it can be corrected without asking.
    var sure: String?
    /// Around its ink, and where the next word on the line begins.
    var frame: CGRect, room: CGFloat
    /// Its strokes, which belong to one revision of the ink only.
    var strokes: [Int], ink: InkID?
    /// Words nearby on the same line that are spelled well, to show how this person writes.
    var sample: Sample?
    struct Sample: Hashable { var text: String, strokes: [Int] }
}

/// Finds misspelled words in ink and writes them again.
enum Spelling {
    /// Loaded with the first word that is written.
    static let writer: PenWriter? = Bundle.main.url(forResource: "writer", withExtension: "bin").flatMap { try? Data(contentsOf: $0) }.flatMap { PenWriter($0) }
    struct Word { var text: String, others: [String], box: CGRect, strokes: [Int] = [] }

    /// `avoid` is where there is math.
    static func find(_ d: PKDrawing, size: CGSize, ink id: InkID?, avoid: [CGRect], items: [CGRect] = []) async -> [Misspelled] {
        let rows = autoreleasepool { () -> [[Word]] in read(d, size) }
        if Task.isCancelled { return [] }
        let boxes = d.strokes.map(\.renderBounds)
        var out: [Misspelled] = []
        let signs = Set("=+×÷√")
        for row in rows {
            // A line with a sum in it is left alone.
            let isMath = row.contains { w in w.text.contains(where: signs.contains) || avoid.contains { $0.intersects(w.box) } }
            if isMath { continue }
            for (i, w) in row.enumerated() {
                if Task.isCancelled { return [] }
                guard !w.strokes.isEmpty, let guesses = await SpellingRules.guesses(for: w.text, others: w.others, isFirst: i == 0) else { continue }
                let ink = w.strokes.reduce(CGRect.null) { $0.union(boxes[$1]) }, own = Set(w.strokes)
                // The new word must stop before whatever is to the right of the old one, also a drawing or a text box.
                var next = i + 1 < row.count ? row[i + 1].box.minX - w.box.height * 0.25 : size.width - 12
                for b in boxes.enumerated().filter({ !own.contains($0.offset) }).map(\.element) + items where b.minY < ink.maxY && b.maxY > ink.minY && b.maxX > ink.maxX {
                    next = min(next, max(b.minX, ink.maxX) - w.box.height * 0.15)
                }
                var sample: Misspelled.Sample?
                let near = row.indices.filter { $0 != i }.sorted { abs($0 - i) < abs($1 - i) }
                for o in near {
                    let other = row[o]
                    guard other.text.count > 3, !other.strokes.isEmpty, PenWriter.canWrite(other.text), await SpellingRules.isGood(other.text) else { continue }
                    sample = Misspelled.Sample(text: other.text, strokes: other.strokes)
                    break
                }
                // A number in the row may belong to a sum.
                var sure = row.contains { $0.text.contains(where: \.isNumber) } ? nil : CommonMistakes.sure(w.text, guesses: guesses, others: w.others)
                if sure != nil {
                    // Among words of another language, a word that looks misspelled is probably right.
                    func others(_ r: [Word]) -> [String] { r.map(\.text).filter { $0 != w.text && $0.count > 2 && $0.allSatisfy(\.isLetter) } }
                    var all = others(row), good = 0
                    if all.count < 2 { all = Array(others(rows.flatMap { $0 }).prefix(20)) }
                    for t in all where await SpellingRules.isGood(t) { good += 1 }
                    if good * 3 < all.count * 2 { sure = nil }
                }
                out.append(Misspelled(word: w.text, guesses: guesses, sure: sure, frame: ink, room: next, strokes: w.strokes, ink: id, sample: sample))
            }
        }
        return out
    }

    /// The words of a page, row by row, each with its strokes. A word has none if it is not certain which are its own.
    static func read(_ d: PKDrawing, _ size: CGSize) -> [[Word]] {
        guard let p = HandwritingReader.picture(d, size) else { return [] }
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        // Otherwise it hands back what should have been written.
        r.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(cgImage: p.image).perform([r])) != nil else { return [] }
        var out = (r.results ?? []).compactMap { o -> [Word]? in
            let all = o.topCandidates(5)
            guard let best = all.first, best.confidence >= 0.3 else { return nil }
            let others = all.dropFirst().map { $0.string.split(separator: " ").map(String.init) }
            let parts = best.string.split(separator: " ")
            return parts.enumerated().compactMap { n, s in
                guard let b = try? best.boundingBox(for: s.startIndex..<s.endIndex)?.boundingBox else { return nil }
                let box = CGRect(x: p.area.minX + b.minX * p.area.width, y: p.area.minY + (1 - b.maxY) * p.area.height, width: b.width * p.area.width, height: b.height * p.area.height)
                return Word(text: String(s), others: others.compactMap { $0.count == parts.count ? $0[n] : nil }, box: box)
            }
        }
        // Each stroke belongs to the word it is most in. One that is in two words means that neither can be changed.
        // So does a line under or through a word, a ring around it, or a stroke that is only partly in it.
        var shared: [(Int, Int)] = []
        for (n, s) in d.strokes.enumerated() where s.kind != .highlighter {
            let b = s.renderBounds
            var best: (row: Int, word: Int, part: CGFloat)?, second: (row: Int, word: Int, part: CGFloat)?
            for i in out.indices {
                for j in out[i].indices {
                    let o = out[i][j].box.insetBy(dx: -2, dy: -4).intersection(b)
                    guard !o.isNull else { continue }
                    let part = o.width / max(b.width, 1) * o.height / max(b.height, 1), w = out[i][j].box
                    if part > 0.1, part < 0.45 || b.width > max(b.height * 4, w.width * 0.5) || b.width > w.width * 0.8 && b.height > w.height * 1.35 { shared.append((i, j)); continue }
                    if part > best?.part ?? 0 { second = best; best = (i, j, part) } else if part > second?.part ?? 0 { second = (i, j, part) }
                }
            }
            guard let best, best.part >= 0.45 else { continue }
            out[best.row][best.word].strokes.append(n)
            if let second, second.part > 0.25 { shared += [(best.row, best.word), (second.row, second.word)] }
        }
        // A ring ends where it began, with other strokes of the word inside.
        for i in out.indices {
            for j in out[i].indices {
                let all = out[i][j].strokes
                for n in all where all.count > 2 {
                    let s = d.strokes[n], b = s.renderBounds
                    guard let from = s.path.first?.location.applying(s.transform), let to = s.path.last?.location.applying(s.transform), hypot(from.x - to.x, from.y - to.y) < b.width * 0.35 else { continue }
                    if all.filter({ $0 != n && b.contains(CGPoint(x: d.strokes[$0].renderBounds.midX, y: d.strokes[$0].renderBounds.midY)) }).count > 1, b.width > out[i][j].box.width * 0.5 { shared.append((i, j)) }
                }
            }
        }
        for (i, j) in shared { out[i][j].strokes = [] }
        return out
    }

    /// The new strokes, in the ink, place and size of the old ones. Nil if no try could be read back as the word.
    static func rewrite(_ m: Misspelled, as word: String, in d: PKDrawing, writer: PenWriter) -> [PKStroke]? {
        guard let model = m.strokes.first.map({ d.strokes[$0] }) else { return nil }
        // The body of the word says how tall the writing is, without the thickness of the pen.
        // Not the first point: the Pencil often lands lightly.
        let every = m.strokes.flatMap { Array(d.strokes[$0].path) }.sorted { ($0.size.width, $0.force) < ($1.size.width, $1.force) }, middle = every.isEmpty ? nil : every[every.count / 2]
        let t = model.transform, thick = (middle?.size.width ?? 2) * sqrt(abs(t.a * t.d - t.b * t.c)), box = m.frame.insetBy(dx: thick / 2, dy: thick / 2)
        func points(_ list: [Int]) -> [[Point]] { list.map { n in let s = d.strokes[n]; return s.path.interpolatedPoints(by: .distance(2)).map { let p = $0.location.applying(s.transform); return Point(p.x, p.y) } } }
        let shown = m.sample.map { (text: $0.text, strokes: points($0.strokes)) }
        // It counts as written when the word was, for playing a recording.
        let written = m.strokes.map { d.strokes[$0].path.creationDate }.min() ?? Date()
        for seed in 0..<6 {
            if Task.isCancelled { return nil }
            // The last tries do without the sample, in case it was more trouble than help.
            guard let made = writer.write(word, like: seed < 4 ? shown : nil, neatness: 1.2 + Float(seed) * 0.2, seed: UInt64(seed)),
                  let placed = WordFit.place(made, saying: word, over: m.word, at: Rect(box), room: m.room - thick * 2) else { continue }
            let strokes = placed.enumerated().map { stroke($1, like: model, middle: middle, thick: thick, date: written.addingTimeInterval(Double($0) * 0.01)) }
            if reads(strokes, as: word) { return strokes }
        }
        return nil
    }
    private static func stroke(_ points: [Point], like s: PKStroke, middle: PKStrokePoint?, thick: CGFloat, date: Date) -> PKStroke {
        let first = middle, list = points.count > 1 ? points : points + points
        let made = list.enumerated().map { i, p in
            PKStrokePoint(location: CGPoint(x: p.x, y: p.y), timeOffset: Double(i) * 0.012, size: CGSize(width: thick, height: thick), opacity: first?.opacity ?? 1, force: first?.force ?? 1, azimuth: first?.azimuth ?? 0, altitude: first?.altitude ?? .pi / 2)
        }
        return PKStroke(ink: s.ink, path: PKStrokePath(controlPoints: made, creationDate: date))
    }
    private static func reads(_ s: [PKStroke], as word: String) -> Bool {
        let d = PKDrawing(strokes: s), b = d.bounds
        return autoreleasepool { () -> Bool in
            guard !b.isNull, let p = HandwritingReader.picture(d, CGSize(width: b.maxX + 40, height: b.maxY + 40)) else { return false }
            let r = VNRecognizeTextRequest()
            r.recognitionLevel = .accurate
            r.usesLanguageCorrection = false
            guard (try? VNImageRequestHandler(cgImage: p.image).perform([r])) != nil, let o = r.results, o.count == 1 else { return false }
            return o[0].topCandidates(3).contains { $0.string.lowercased() == word.lowercased() }
        }
    }
}

/// What counts as misspelled.
@MainActor enum SpellingRules {
    private static let checker = UITextChecker(), key = "SpellingIgnored"
    private static var ignored: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func ignore(_ w: String) { known = [:]; UserDefaults.standard.set(Array(ignored.union([w.lowercased()])).sorted(), forKey: key) }
    /// Words already looked up, because the whole page is read again after each pause.
    private static var known: [String: [String]] = [:]

    /// Every language this person uses, their first one first.
    private static let languages: [String] = {
        let all = UITextChecker.availableLanguages, mine = Locale.preferredLanguages.map { $0.replacingOccurrences(of: "-", with: "_") }
        var out: [String] = []
        for m in mine { if let l = all.contains(m) ? m : all.first(where: { $0.prefix(2) == m.prefix(2) }), !out.contains(l) { out.append(l) } }
        return out.isEmpty ? ["en_US"] : out
    }()
    private static let isEnglish = languages.contains { $0.hasPrefix("en") }
    static func isGood(_ w: String) -> Bool {
        let t = w.trimmingCharacters(in: .punctuationCharacters), all = NSRange(location: 0, length: t.utf16.count)
        return languages.contains { checker.rangeOfMisspelledWord(in: t, range: all, startingAt: 0, wrap: false, language: $0).location == NSNotFound }
    }
    /// Nil if the word is fine, or if it is not sure what was written.
    static func guesses(for w: String, others: [String], isFirst: Bool = true) -> [String]? {
        // Names, short forms and codes are not looked at.
        let common = isEnglish ? CommonMistakes.fix(w) : nil
        guard w.count > 3 || common != nil, isFirst || w.first?.isLowercase == true, w.allSatisfy(\.isLetter), w.dropFirst().allSatisfy(\.isLowercase), !ignored.contains(w.lowercased()), !isGood(w), !isGood(w.lowercased()) else { return nil }
        // Another way to read the same ink is a proper word, so the ink is hard to read and not misspelled.
        guard common != nil || !others.contains(where: { $0.count > 3 && isGood($0) }) else { return nil }
        if let k = known[w] { return k.isEmpty ? nil : k }
        let near = Array(((common.map { [$0] } ?? []) + guesses(w).filter { $0 != common }).filter(PenWriter.canWrite).prefix(3))
        if known.count > 2000 { known = [:] }
        known[w] = near
        return near.isEmpty ? nil : near
    }
    private static func guesses(_ w: String) -> [String] {
        let all = checker.guesses(forWordRange: NSRange(location: 0, length: w.utf16.count), in: w, language: languages[0]) ?? []
        // "lighl" is "light" with a faint cross on its t.
        guard !all.contains(where: { looksLike($0, w) }) else { return [] }
        // The nearest first. Those as near as each other stay in the order they came.
        let near = all.filter { !$0.contains(" ") && PenWriter.canWrite($0) && abs($0.count - w.count) < 3 }.enumerated().map { (n: $0, w: $1, far: CommonMistakes.distance(w.lowercased(), $1.lowercased())) }
        return Array(near.sorted { ($0.far, $0.n) < ($1.far, $1.n) }.map(\.w).prefix(4))
    }
    private static let alike: [Set<Character>] = [Set("ltifj1"), Set("oau"), Set("uvy"), Set("nhrm"), Set("ceo"), Set("gqy"), Set("bh"), Set("dl"), Set("wv"), Set("sz")]
    /// The two differ only in letters that are easily read as one another.
    static func looksLike(_ a: String, _ b: String) -> Bool {
        a.count == b.count && a != b && zip(a.lowercased(), b.lowercased()).allSatisfy { x, y in x == y || alike.contains { $0.contains(x) && $0.contains(y) } }
    }
}

/// The dotted lines under misspelled words. They are never part of the note.
final class SpellingView: UIView, UIEditMenuInteractionDelegate {
    private(set) var words: [Misspelled] = []
    var fix: ((Misspelled, String) -> Void)?, ignore: ((Misspelled) -> Void)?
    private let lines = CAShapeLayer()
    private var chosen: Misspelled?
    private lazy var menu = UIEditMenuInteraction(delegate: self)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        lines.strokeColor = UIColor.systemRed.cgColor
        lines.fillColor = nil
        lines.lineWidth = 2
        lines.lineCap = .round
        lines.lineDashPattern = [0.1, 5]
        layer.addSublayer(lines)
        addInteraction(menu)
    }
    required init?(coder: NSCoder) { nil }
    /// The canvas asks `word(at:)`, so the Pencil can write across a line.
    override func hitTest(_ p: CGPoint, with event: UIEvent?) -> UIView? { nil }

    func show(_ new: [Misspelled]) {
        guard new != words else { return }
        words = new
        let path = UIBezierPath()
        for w in new {
            path.move(to: CGPoint(x: w.frame.minX, y: w.frame.maxY + 5))
            path.addLine(to: CGPoint(x: w.frame.maxX, y: w.frame.maxY + 5))
        }
        lines.path = path.cgPath
        accessibilityElements = new.map { w in
            let e = UIAccessibilityElement(accessibilityContainer: self)
            e.accessibilityLabel = "“\(w.word)” may be misspelled"
            e.accessibilityTraits = .button
            e.accessibilityFrameInContainerSpace = w.frame
            return e
        }
    }
    func word(at p: CGPoint) -> Misspelled? { words.first { $0.frame.insetBy(dx: -4, dy: -10).contains(p) } }
    func showMenu(_ w: Misspelled) {
        chosen = w
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: w.frame.midX, y: w.frame.minY)))
    }
    func editMenuInteraction(_ i: UIEditMenuInteraction, targetRectFor _: UIEditMenuConfiguration) -> CGRect { chosen?.frame ?? .null }
    func editMenuInteraction(_ i: UIEditMenuInteraction, menuFor c: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let w = chosen else { return nil }
        return UIMenu(children: w.guesses.map { g in UIAction(title: g) { [weak self] _ in self?.fix?(w, g) } }
            + [UIAction(title: "Ignore “\(w.word)”") { [weak self] _ in self?.ignore?(w) }])
    }
}
