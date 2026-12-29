import NotesCore
import PencilKit
import UIKit
import Vision

/// A handwritten word that is probably misspelled.
struct Misspelled: Hashable {
    var word: String, guesses: [String]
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
    private struct Word { var text: String, others: [String], box: CGRect, strokes: [Int] = [] }

    /// `avoid` is where there is math.
    static func find(_ d: PKDrawing, size: CGSize, ink id: InkID?, avoid: [CGRect]) async -> [Misspelled] {
        let rows = autoreleasepool { () -> [[Word]] in read(d, size) }
        var out: [Misspelled] = []
        let signs = Set("=+×÷√")
        for row in rows {
            // A line with a sum in it is left alone.
            let isMath = row.contains { w in w.text.contains(where: signs.contains) || avoid.contains { $0.intersects(w.box) } }
            if isMath { continue }
            for (i, w) in row.enumerated() {
                if Task.isCancelled { return [] }
                guard !w.strokes.isEmpty, let guesses = await SpellingRules.guesses(for: w.text, others: w.others) else { continue }
                let next = i + 1 < row.count ? row[i + 1].box.minX - w.box.height * 0.25 : size.width - 12
                let ink = w.strokes.reduce(CGRect.null) { $0.union(d.strokes[$1].renderBounds) }
                var sample: Misspelled.Sample?
                let near = row.indices.filter { $0 != i }.sorted { abs($0 - i) < abs($1 - i) }
                for o in near {
                    let other = row[o]
                    guard other.text.count > 3, !other.strokes.isEmpty, PenWriter.canWrite(other.text), await SpellingRules.isGood(other.text) else { continue }
                    sample = Misspelled.Sample(text: other.text, strokes: other.strokes)
                    break
                }
                out.append(Misspelled(word: w.text, guesses: guesses, frame: ink, room: next, strokes: w.strokes, ink: id, sample: sample))
            }
        }
        return out
    }

    private static func read(_ d: PKDrawing, _ size: CGSize) -> [[Word]] {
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
        var shared: [(Int, Int)] = []
        for (n, s) in d.strokes.enumerated() where s.kind != .highlighter {
            let b = s.renderBounds
            var best: (row: Int, word: Int, part: CGFloat)?, second: (row: Int, word: Int, part: CGFloat)?
            for i in out.indices {
                for j in out[i].indices {
                    let o = out[i][j].box.insetBy(dx: -2, dy: -4).intersection(b)
                    guard !o.isNull else { continue }
                    let part = o.width / max(b.width, 1) * min(1, o.height / max(b.height, 1) + 0.3)
                    if part > best?.part ?? 0 { second = best; best = (i, j, part) } else if part > second?.part ?? 0 { second = (i, j, part) }
                }
            }
            guard let best, best.part > 0.3 else { continue }
            out[best.row][best.word].strokes.append(n)
            if let second, second.part > 0.25 { shared += [(best.row, best.word), (second.row, second.word)] }
        }
        for (i, j) in shared { out[i][j].strokes = [] }
        return out
    }

    /// The new strokes, in the ink, place and size of the old ones. Nil if no try could be read back as the word.
    static func rewrite(_ m: Misspelled, as word: String, in d: PKDrawing, writer: PenWriter) -> [PKStroke]? {
        guard let model = m.strokes.first.map({ d.strokes[$0] }) else { return nil }
        // The body of the word says how tall the writing is, without the thickness of the pen.
        let thick = model.path.first?.size.width ?? 2, box = m.frame.insetBy(dx: thick / 2, dy: thick / 2)
        func points(_ list: [Int]) -> [[Point]] { list.map { n in let s = d.strokes[n]; return s.path.interpolatedPoints(by: .distance(2)).map { let p = $0.location.applying(s.transform); return Point(p.x, p.y) } } }
        let shown = m.sample.map { (text: $0.text, strokes: points($0.strokes)) }
        for seed in 0..<6 {
            if Task.isCancelled { return nil }
            // The last tries do without the sample, in case it was more trouble than help.
            guard let made = writer.write(word, like: seed < 4 ? shown : nil, neatness: 1.2 + Float(seed) * 0.2, seed: UInt64(seed)),
                  let placed = WordFit.place(made, saying: word, over: m.word, at: Rect(box), room: m.room - thick * 2) else { continue }
            let strokes = placed.map { stroke($0, like: model, thick: thick) }
            if reads(strokes, as: word) { return strokes }
        }
        return nil
    }
    private static func stroke(_ points: [Point], like s: PKStroke, thick: CGFloat) -> PKStroke {
        let first = s.path.first, list = points.count > 1 ? points : points + points
        let made = list.enumerated().map { i, p in
            PKStrokePoint(location: CGPoint(x: p.x, y: p.y), timeOffset: Double(i) * 0.012, size: CGSize(width: thick, height: thick), opacity: first?.opacity ?? 1, force: first?.force ?? 1, azimuth: first?.azimuth ?? 0, altitude: first?.altitude ?? .pi / 2)
        }
        return PKStroke(ink: s.ink, path: PKStrokePath(controlPoints: made, creationDate: Date()))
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
    static func ignore(_ w: String) { UserDefaults.standard.set(Array(ignored.union([w.lowercased()])).sorted(), forKey: key) }

    private static var language: String {
        let all = UITextChecker.availableLanguages, mine = Locale.preferredLanguages.map { $0.replacingOccurrences(of: "-", with: "_") }
        return mine.first(where: all.contains) ?? mine.compactMap { m in all.first { $0.prefix(2) == m.prefix(2) } }.first ?? "en_US"
    }
    static func isGood(_ w: String) -> Bool {
        let t = w.trimmingCharacters(in: .punctuationCharacters)
        return checker.rangeOfMisspelledWord(in: t, range: NSRange(location: 0, length: t.utf16.count), startingAt: 0, wrap: false, language: language).location == NSNotFound
    }
    /// Nil if the word is fine, or if it is not sure what was written.
    static func guesses(for w: String, others: [String]) -> [String]? {
        // Names, short forms and codes are not looked at.
        guard w.count > 3, w.allSatisfy(\.isLetter), w.dropFirst().allSatisfy(\.isLowercase), !ignored.contains(w.lowercased()), !isGood(w), !isGood(w.lowercased()) else { return nil }
        // Another way to read the same ink is a proper word, so the ink is hard to read and not misspelled.
        guard !others.contains(where: { $0.count > 3 && isGood($0) }) else { return nil }
        let all = checker.guesses(forWordRange: NSRange(location: 0, length: w.utf16.count), in: w, language: language) ?? []
        // "lighl" is "light" with a faint cross on its t.
        guard !all.contains(where: { looksLike($0, w) }) else { return nil }
        let near = all.filter { !$0.contains(" ") && PenWriter.canWrite($0) && abs($0.count - w.count) < 3 }.prefix(3)
        return near.isEmpty ? nil : Array(near)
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
