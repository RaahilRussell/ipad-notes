import Foundation

public enum Tool: String, Codable, Sendable, CaseIterable {
    case lasso, writing, eraser, text, math, image, shape, sticky, laser
    public var name: String {
        switch self {
        case .lasso: "Lasso"
        case .writing: "Write"
        case .eraser: "Eraser"
        case .text: "Text"
        case .math: "Math"
        case .image: "Image"
        case .shape: "Shapes"
        case .sticky: "Sticky Note"
        case .laser: "Laser"
        }
    }
    /// What the app can do today. Unfinished tools stay out of the bar.
    public static let finished: [Tool] = [.lasso, .writing, .eraser, .text, .math, .image]
}
public enum WritingKind: String, Codable, Sendable, CaseIterable { case pen, pencil, highlighter }
public enum PenType: String, Codable, Sendable, CaseIterable { case ball, fountain, brush, crayon, monoline }
public enum InkAnswerMode: String, Sendable, CaseIterable { case auto, suggest, off }
public enum EraserMode: String, Codable, Sendable, CaseIterable { case precise, stroke }

public struct WritingStyle: Hashable, Codable, Sendable {
    public static let mostColors = 12
    public var colors: [RGBA]
    public var widths: [Double]
    public private(set) var colorIndex = 0, widthIndex = 1
    public init(colors: [UInt32], widths: [Double]) {
        self.colors = colors.map { RGBA(hex: $0) }
        self.widths = widths
    }
    public var color: RGBA { colors.indices.contains(colorIndex) ? colors[colorIndex] : RGBA(hex: 0x26231F) }
    public var width: Double { widths.indices.contains(widthIndex) ? widths[widthIndex] : 2 }
    public mutating func pickColor(_ i: Int) { if colors.indices.contains(i) { colorIndex = i } }
    public mutating func pickWidth(_ i: Int) { if widths.indices.contains(i) { widthIndex = i } }
    /// Adds and picks a color. False when the row is full.
    public mutating func add(_ c: RGBA) -> Bool {
        if let i = colors.firstIndex(of: c) { colorIndex = i; return true }
        guard colors.count < Self.mostColors else { return false }
        colors.append(c)
        colorIndex = colors.count - 1
        return true
    }
    public mutating func removeColor(_ i: Int) {
        guard colors.count > 1, colors.indices.contains(i) else { return }
        colors.remove(at: i)
        if colorIndex >= i { colorIndex = max(0, colorIndex - 1) }
    }
}

/// The chosen tools and their settings, remembered between launches.
/// How new typed text looks.
public struct TypingStyle: Hashable, Codable, Sendable {
    public static let sizes: [Double] = [10, 12, 14, 16, 18, 20, 24, 28, 32, 40, 48, 64, 80, 96]
    public var size = 18.0, bold = false, color = RGBA(hex: 0x26231F)
    public init() {}
    public init(_ t: TextBox) { size = t.size; bold = t.bold; color = t.color }
    public func on(_ t: TextBox) -> TextBox { var t = t; t.size = size; t.bold = bold; t.color = color; return t }
    /// The next size up or down. Nil at the end.
    public func next(bigger: Bool) -> Double? { bigger ? Self.sizes.first { $0 > size + 0.01 } : Self.sizes.last { $0 < size - 0.01 } }
}

/// Where the floating palette is: along an edge, or tucked into a corner as one small button.
public struct PalettePlace: Hashable, Codable, Sendable {
    public enum Edge: String, Codable, Sendable { case top, bottom, left, right }
    public var edge = Edge.top, isTucked = false
    /// The corner it is tucked into.
    public var isLow = true, isRight = true
    public init() {}
    public var isUpright: Bool { edge == .left || edge == .right }
    /// Lets go at a place, from 0 to 1 across the page area. A corner tucks it away, as in Apple's apps.
    public static func dropped(x: Double, y: Double) -> PalettePlace {
        var p = PalettePlace()
        let side = min(x, 1 - x), end = min(y, 1 - y)
        p.isRight = x > 0.5
        p.isLow = y > 0.5
        p.isTucked = side < 0.13 && end < 0.1
        p.edge = side < end ? (p.isRight ? .right : .left) : (p.isLow ? .bottom : .top)
        return p
    }
}

public struct ToolState: Hashable, Codable, Sendable {
    public private(set) var tool = Tool.writing
    public var kind = WritingKind.pen { didSet { tool = .writing } }
    public var penType = PenType.ball
    public var styles: [WritingKind: WritingStyle] = ToolState.defaultStyles
    public var eraser = EraserMode.precise, eraserWidth = 14.0
    /// What the eraser may remove.
    public var erases: Set<WritingKind> = Set(WritingKind.allCases)
    public var returnsAfterErasing = false
    public var scribbleErases = true, holdMakesShapes = true, fingerDraws = false, isCompact = false, degrees = false
    /// Answers handwritten sums that end in =.
    public var answersInk = true
    // Optional so older saved tool palettes decode without losing any custom settings.
    private var suggestsInk: Bool?
    public var inkAnswerMode: InkAnswerMode {
        get { answersInk ? (suggestsInk == true ? .suggest : .auto) : .off }
        set {
            answersInk = newValue != .off
            suggestsInk = newValue == .suggest ? true : nil
        }
    }
    private var place: PalettePlace?
    public var palette: PalettePlace { get { place ?? PalettePlace() } set { place = newValue } }
    private var typed: TypingStyle?
    public var typing: TypingStyle { get { typed ?? TypingStyle() } set { typed = newValue } }
    private var before: Tool?
    public init() {}

    /// Reads saved settings. One that is new in this version gets its usual value, and the others are kept.
    public init?(saved: Data) {
        guard let usual = try? JSONEncoder().encode(ToolState()), var all = try? JSONSerialization.jsonObject(with: usual) as? [String: Any],
              let old = try? JSONSerialization.jsonObject(with: saved) as? [String: Any] else { return nil }
        all.merge(old) { $1 }
        guard let d = try? JSONSerialization.data(withJSONObject: all), let t = try? JSONDecoder().decode(ToolState.self, from: d) else { return nil }
        self = t
    }

    public static let defaultStyles: [WritingKind: WritingStyle] = [
        .pen: WritingStyle(colors: [0x26231F, 0x1F5FA8, 0xB4472A, 0x3F7A57, 0x8A4FB0], widths: [1.6, 2.6, 5]),
        .pencil: WritingStyle(colors: [0x26231F, 0x5F5A52, 0x1F5FA8], widths: [2, 3.5, 7]),
        .highlighter: WritingStyle(colors: [0xFFE066, 0xA9DE9C, 0xF5A9C6, 0xA3CBF2], widths: [12, 20, 32]),
    ]
    public var style: WritingStyle {
        get { styles[kind] ?? Self.defaultStyles[kind]! }
        set { styles[kind] = newValue }
    }
    public mutating func pick(_ t: Tool) {
        guard t != tool else { return }
        before = tool
        tool = t
    }
    /// Pencil double tap: to the eraser, or back.
    public mutating func switchEraser() { pick(tool == .eraser ? (before ?? .writing) : .eraser) }
    public mutating func pickPrevious() { pick(before ?? (tool == .writing ? .eraser : .writing)) }
    public mutating func strokeEnded() {
        if tool == .eraser, returnsAfterErasing { pick(before ?? .writing) }
    }
}

/// Which buttons fit in the main bar.
public struct BarLayout: Hashable, Sendable {
    public enum Button: Hashable, Sendable { case home, pages, search, readOnly, tool(Tool), more, record, addPage, share, ask, options }
    public static let buttonWidth = 44.0, margin = 12.0, gap = 16.0
    public var left: [Button], center: [Button], right: [Button]
    /// Tools behind ⌄.
    public var hidden: [Tool]

    /// `hasHome` when there is no row of tabs, which has the way to the library otherwise.
    public init(width: Double, tools: [Tool] = Tool.finished, hasHome: Bool = false) {
        let home: [Button] = hasHome ? [.home] : []
        var left: [Button] = home + [.pages, .search, .readOnly], right: [Button] = [.record, .addPage, .share, .ask, .options]
        let always: [Tool] = [.lasso, .writing, .eraser]
        func room() -> Int {
            // The tools stay centered, so the wider side counts twice.
            let side = Double(max(left.count, right.count)) * Self.buttonWidth + Self.margin + Self.gap
            return Int((width - 2 * side) / Self.buttonWidth)
        }
        if room() < tools.count { right.removeFirst() }
        // On a narrow screen, side buttons go before the three main tools do.
        if room() < always.count + 1 { right = [.addPage, .options] ; left = home + [.pages, .readOnly] }
        if room() < always.count + 1 { right = [.options]; left = hasHome ? home : [.pages] }
        let main = tools.filter(always.contains), rest = tools.filter { !always.contains($0) }
        let fits = room() >= tools.count
        let shown = fits ? rest : Array(rest.prefix(max(0, room() - main.count - 1)))
        self.left = left
        self.right = right
        hidden = Array(rest.dropFirst(shown.count))
        center = (main + shown).map { .tool($0) } + (hidden.isEmpty ? [] : [.more])
    }
    /// Buttons that do not fit. They go in the Options menu.
    public var missing: [Button] { [.pages, .search, .readOnly, .record, .addPage, .share, .ask].filter { !left.contains($0) && !right.contains($0) } }
    public var neededWidth: Double {
        2 * (Double(max(left.count, right.count)) * Self.buttonWidth + Self.margin + Self.gap) + Double(center.count) * Self.buttonWidth
    }
}
