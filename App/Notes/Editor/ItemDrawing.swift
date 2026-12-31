import NotesCore
import UIKit

/// Draws items in page units: on screen, in thumbnails and in PDFs.
enum ItemDrawing {
    static func font(_ t: TextBox) -> UIFont { .systemFont(ofSize: t.size, weight: t.bold ? .semibold : .regular) }
    static func font(_ m: MathLine) -> UIFont {
        let d = UIFont.systemFont(ofSize: m.size).fontDescriptor
        return UIFont(descriptor: d.withDesign(.serif) ?? d, size: m.size)
    }
    static func text(_ t: TextBox, dark: Bool) -> NSAttributedString {
        NSAttributedString(string: t.text, attributes: [.font: font(t), .foregroundColor: t.color.ui(dark: dark)])
    }
    /// The line, then its answer in blue or its problem in red.
    static func math(_ m: MathLine, _ r: LineResult?, dark: Bool, hideSource: Bool = false) -> NSAttributedString {
        let color = hideSource ? UIColor.clear : RGBA(hex: 0x26231F).ui(dark: dark)
        let out = NSMutableAttributedString(string: m.source, attributes: [.font: font(m), .foregroundColor: color])
        func add(_ s: String, _ c: UIColor, _ size: Double) {
            out.append(NSAttributedString(string: "  " + s, attributes: [.font: font(m).withSize(size), .foregroundColor: c]))
        }
        switch r {
        case .answer(let q, let exact): add(q.text() + (exact.map { "  or \($0)" } ?? ""), Theme.answer(dark: dark), m.size)
        case .error(let e): add(e.message, UIColor(hex: dark ? 0xF2A59F : 0xB3261E), max(12, m.size * 0.6))
        default: break
        }
        return out
    }
    /// The answer or problem as text, to see whether it changed.
    static func shown(_ r: LineResult?) -> String {
        switch r {
        case .answer(let q, let exact): q.text() + (exact ?? "")
        case .error(let e): "!" + e.message
        default: ""
        }
    }
    static func measure(_ s: NSAttributedString, width: CGFloat = .greatestFiniteMagnitude) -> CGSize {
        let b = s.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return CGSize(width: ceil(b.width), height: ceil(b.height))
    }

    /// The space an item needs on the page, with its answer.
    static func frame(_ i: Item, _ r: LineResult?) -> CGRect {
        switch i {
        case .text(let t): return CGRect(origin: t.frame.cg.origin, size: CGSize(width: t.frame.width, height: max(t.frame.height, measure(text(t, dark: false), width: t.frame.width).height)))
        case .math(let m): return CGRect(origin: m.frame.cg.origin, size: measure(math(m, r, dark: false)))
        case .shape(let s): return s.frame.grown(by: s.width / 2 + 1).cg
        default: return i.frame.cg
        }
    }

    /// Where the words are in typed text and math.
    static func places(of words: SearchWords, in i: Item) -> [CGRect] {
        let s: NSAttributedString, text: String
        switch i {
        case .text(let t): (s, text) = (self.text(t, dark: false), t.text)
        case .math(let m): (s, text) = (math(m, nil, dark: false), m.source)
        default: return []
        }
        let found = words.ranges(in: text), f = frame(i, nil)
        guard !found.isEmpty else { return [] }
        var width = f.width
        if case .math = i { width = .greatestFiniteMagnitude }
        let store = NSTextStorage(attributedString: s), layout = NSLayoutManager(), box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        box.lineFragmentPadding = 0
        layout.addTextContainer(box)
        store.addLayoutManager(layout)
        return found.map {
            let glyphs = layout.glyphRange(forCharacterRange: NSRange($0, in: text), actualCharacterRange: nil)
            return layout.boundingRect(forGlyphRange: glyphs, in: box).offsetBy(dx: f.minX, dy: f.minY)
        }
    }

    static func draw(_ i: Item, _ r: LineResult?, dark: Bool, hideSource: Bool = false, in ctx: CGContext) {
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }
        switch i {
        case .text(let t): if !hideSource { text(t, dark: dark).draw(with: frame(i, r), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil) }
        case .math(let m): math(m, r, dark: dark, hideSource: hideSource).draw(with: frame(i, r), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        case .shape(let s):
            let p = path(s)
            if let f = s.fill { f.ui(dark: dark).setFill(); p.fill() }
            s.color.ui(dark: dark).setStroke()
            p.stroke()
        case .image: break      // drawn under the ink
        case .graph, .sticky, .tape, .unknown: break     // not made by this version
        }
    }
    private static func path(_ s: PageShape) -> UIBezierPath {
        let f = s.frame.cg, p: UIBezierPath
        switch s.kind {
        case .rectangle: p = UIBezierPath(rect: f)
        case .oval: p = UIBezierPath(ovalIn: f)
        case .triangle:
            p = UIBezierPath()
            let c = s.triangle.map(\.cg)
            p.move(to: c[0])
            p.addLine(to: c[1])
            p.addLine(to: c[2])
            p.close()
        case .line, .arrow:
            p = UIBezierPath()
            p.move(to: s.start.cg)
            p.addLine(to: s.end.cg)
            if s.kind == .arrow {
                let a = atan2(s.end.y - s.start.y, s.end.x - s.start.x), n = 8 + s.width * 2
                for t in [a + 2.6, a - 2.6] { p.move(to: s.end.cg); p.addLine(to: CGPoint(x: s.end.x + n * cos(t), y: s.end.y + n * sin(t))) }
            }
        }
        p.lineWidth = s.width
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        return p
    }
}
