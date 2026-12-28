import Charts
import NotesCore
import SwiftUI

/// The colors of the lines on a graph, in order, each with a step for dark paper. Neighbors stay apart for color-blind eyes too.
enum GraphColors {
    static let light: [UInt32] = [0x257DE0, 0xF47230, 0x00B894, 0xF2A600, 0xEE7FAC, 0x008A17, 0x6A4CE2, 0xEC4647]
    static let dark: [UInt32] = [0x338CED, 0xE76624, 0x00A888, 0xD28E05, 0xE24D8B, 0x0AAC23, 0x9887EF, 0xEB6263]
    static let names = ["Blue", "Orange", "Aqua", "Yellow", "Pink", "Green", "Violet", "Red"]

    static func color(_ l: GraphLine, at n: Int, dark isDark: Bool) -> UIColor {
        if let c = l.color, !light.contains(where: { RGBA(hex: $0) == c }) { return c.ui(dark: isDark) }
        let i = light.firstIndex { RGBA(hex: $0) == l.color } ?? n % light.count
        return UIColor(hex: (isDark ? dark : light)[i])
    }
}

/// One line of a graph, looked up.
struct GraphEntry: Identifiable {
    let id: Int, line: GraphLine, equation: GraphEquation?, problem: String?, color: Color

    static func all(_ g: Graph, _ readings: [ItemID: GraphReading], dark: Bool) -> [GraphEntry] {
        g.lines.enumerated().map { n, l in
            var e: GraphEquation?, problem: String?
            switch readings[l.line] {
            case .graph(let x): e = x
            case .problem(let p): problem = p.message
            case nil: problem = "There is no equation here any more"
            }
            return GraphEntry(id: n, line: l, equation: e, problem: problem, color: Color(uiColor: GraphColors.color(l, at: n, dark: dark)))
        }
    }
}

/// A graph as it looks on the page, on screen and in PDFs.
struct GraphPlot: View {
    let graph: Graph, readings: [ItemID: GraphReading], dark: Bool
    var touch: GraphTouch?
    /// A PDF cannot hold a 3D graph.
    var isPrinted = false
    /// Where the curves are, inside the graph's own frame.
    var onArea: (CGRect) -> Void = { _ in }
    var onTurn: (_ turn: Double, _ tilt: Double) -> Void = { _, _ in }

    static let space = "graph"
    private var ink: Color { Color(uiColor: RGBA(hex: 0x26231F).ui(dark: dark)) }
    private var small: Color { Color(uiColor: UIColor(hex: dark ? 0xB5AEA3 : 0x5F5A52)) }

    /// 3D if the first equation that can be read is a surface. The two kinds do not mix.
    static func isSolid(_ entries: [GraphEntry]) -> Bool { entries.first { $0.equation != nil }?.equation?.isSurface ?? false }

    var body: some View {
        let entries = GraphEntry.all(graph, readings, dark: dark), solid = Self.isSolid(entries)
        let shown = entries.filter { $0.line.isHidden != true && $0.equation?.isSurface == solid }
        VStack(alignment: .leading, spacing: 6) {
            legend(entries, solid: solid)
            if !solid { flat(shown) }
            else if isPrinted { message("3D graphs can only be seen in the app.") }
            else if #available(iOS 26, *) { GraphSolid(graph: graph, shown: shown, small: small, onTurn: onTurn) }
            else { message("3D graphs need iPadOS 26.") }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: dark ? UIColor(hex: 0x24221F) : .white), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink.opacity(0.25), lineWidth: 1))
        .coordinateSpace(.named(Self.space))
        .environment(\.colorScheme, dark ? .dark : .light)
        .environment(\.dynamicTypeSize, .large)      // sizes are page units, like everything on the page
    }

    private func message(_ s: String) -> some View {
        Text(s).font(.system(size: 14)).foregroundStyle(small).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func legend(_ entries: [GraphEntry], solid: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(entries) { e in
                HStack(spacing: 6) {
                    Circle().fill(e.color).frame(width: 9, height: 9)
                    if let q = e.equation {
                        Text(q.text + (q.unit.map { "  (\($0))" } ?? "")).foregroundStyle(ink)
                        if q.isSurface != solid { Text(solid ? "Not shown in 3D" : "3D needs a graph of its own").foregroundStyle(small) }
                    } else if let p = e.problem {
                        Text(p).foregroundStyle(Color(uiColor: UIColor(hex: dark ? 0xF2A59F : 0xB3261E)))
                    }
                }
                .opacity(e.line.isHidden == true ? 0.35 : 1)
                .lineLimit(1)
                .font(.system(size: 13, design: .serif))
            }
        }
    }

    // MARK: 2D

    private func flat(_ shown: [GraphEntry]) -> some View {
        let v = graph.view, w = max(graph.frame.width, 1), h = max(graph.frame.height, 1)
        let across = GraphTicks(from: v.left, to: v.right, about: max(2, Int(w / 70))), up = GraphTicks(from: v.bottom, to: v.top, about: max(2, Int(h / 50)))
        return Chart {
            if v.left < 0, v.right > 0 { RuleMark(x: .value("x", 0.0)).foregroundStyle(ink.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1.2)) }
            if v.bottom < 0, v.top > 0 { RuleMark(y: .value("y", 0.0)).foregroundStyle(ink.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1.2)) }
            ForEach(shown) { s in
                if let e = s.equation {
                    LinePlot(x: "x", y: "y") { e.drawn($0, in: v.bottom...v.top) }
                        .foregroundStyle(s.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    ForEach(e.dots(in: v), id: \.self) { PointMark(x: .value("x", $0.x), y: .value("y", $0.y)).foregroundStyle(s.color) }
                }
            }
            if let touch, let s = shown.first(where: { $0.id == touch.index }), let p = place(s, touch.x) {
                RuleMark(x: .value("x", p.x)).foregroundStyle(small.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                PointMark(x: .value("x", p.x), y: .value("y", min(max(p.y, v.bottom), v.top)))
                    .foregroundStyle(s.color)
                    .symbolSize(90)
                    .annotation(position: .top, spacing: 14, overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))) {
                        Text(p.text)
                            .font(.system(size: 14, weight: .medium)).monospacedDigit()
                            .foregroundStyle(ink)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Color(uiColor: UIColor(hex: dark ? 0x3A3733 : 0xFBF8F2)), in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(s.color, lineWidth: 1))
                    }
            }
        }
        .chartXScale(domain: v.left...v.right)
        .chartYScale(domain: v.bottom...v.top)
        .chartLegend(.hidden)
        // Our own numbers: when zoomed far in, the automatic ones all read the same.
        .chartXAxis { axis(across) }
        .chartYAxis { axis(up, wide: true) }
        .chartPlotStyle { $0.clipped() }
        .chartOverlay { proxy in
            GeometryReader { geo in
                let r = proxy.plotFrame.map { geo[$0] } ?? .zero, o = geo.frame(in: .named(Self.space)).origin
                Color.clear.onChange(of: r.offsetBy(dx: o.x, dy: o.y), initial: true) { _, new in onArea(new) }
            }
        }
        .overlay(alignment: .bottomTrailing) { Text(names(shown) { $0.across[0] }).modifier(AxisName(color: small)).offset(x: -4, y: -20) }
        .overlay(alignment: .topLeading) { Text(names(shown) { $0.up }).modifier(AxisName(color: small)).offset(x: 50, y: 2) }
    }
    private func place(_ s: GraphEntry, _ x: Double) -> GraphPlace? {
        s.equation?.reading(near: x, view: graph.view, area: Rect(x: 0, y: 0, width: graph.frame.width, height: graph.frame.height))
    }
    /// The letters on an axis: "x", or "x, t" if the lines use different ones.
    private func names(_ shown: [GraphEntry], _ name: (GraphEquation) -> String) -> String {
        var out: [String] = []
        for e in shown.compactMap(\.equation) where !out.contains(name(e)) { out.append(name(e)) }
        return out.joined(separator: ", ")
    }
    @AxisContentBuilder private func axis(_ t: GraphTicks, wide: Bool = false) -> some AxisContent {
        let texts = Dictionary(zip(t.values, t.texts), uniquingKeysWith: { a, _ in a })
        AxisMarks(position: wide ? .leading : .bottom, values: t.values) { m in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7)).foregroundStyle(ink.opacity(0.16))
            AxisValueLabel(anchor: wide ? .trailing : .top) {
                // Always as wide, so the graph does not jump while it is moved.
                Text(m.as(Double.self).flatMap { texts[$0] } ?? "")
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(small).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: wide ? 40 : nil, alignment: .trailing)
            }
        }
    }
}

private struct AxisName: ViewModifier {
    let color: Color
    func body(content: Content) -> some View { content.font(.system(size: 13, design: .serif).italic()).foregroundStyle(color) }
}

/// `z = f(x, y)`, drawn, lit and turned by Swift Charts.
@available(iOS 26, *)
private struct GraphSolid: View {
    let graph: Graph, shown: [GraphEntry], small: Color, onTurn: (Double, Double) -> Void
    @State private var pose: Chart3DPose?

    var body: some View {
        let v = graph.view, all = shown.compactMap { $0.equation?.heights(in: v) }
        if let low = all.map(\.range.lowerBound).min(), let high = all.map(\.range.upperBound).max(), low < high {
            VStack(spacing: 2) {
                chart(v, low...high)
                // The plot draws a wall at the edge of a gap, and there is no way to turn that off.
                if all.contains(where: \.hasGaps) { Text("Walls straight up or down are gaps. There is no value there.").font(.system(size: 11)).foregroundStyle(small) }
            }
        } else {
            Text(shown.isEmpty ? "Nothing to show" : "No values here").font(.system(size: 14)).foregroundStyle(small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func chart(_ v: GraphViewport, _ heights: ClosedRange<Double>) -> some View {
        let first = shown.first?.equation, cube: ClosedRange<CGFloat> = -0.5...0.5
        let away = GraphTicks(from: v.bottom, to: v.top, about: 4), texts = Dictionary(zip(away.values.map { -$0 }, away.texts), uniquingKeysWith: { a, _ in a })
        return Chart3D(shown) { s in
            // Charts calls the height y, and its z runs towards the viewer. Ours is z, and y runs away.
            if let e = s.equation {
                let plot = SurfacePlot(x: "x", y: "z", z: "y") { x, z in e.drawn(x, -z, in: heights) }
                if shown.count == 1 { plot.foregroundStyle(.heightBased) } else { plot.foregroundStyle(s.color) }
            }
        }
        .chartXScale(domain: v.left...v.right, range: cube)
        .chartYScale(domain: heights, range: cube)
        .chartZScale(domain: -v.top ... -v.bottom, range: cube)
        .chartXAxis { marks(GraphTicks(from: v.left, to: v.right, about: 4)) }
        .chartYAxis { marks(GraphTicks(from: heights.lowerBound, to: heights.upperBound, about: 4)) }
        .chartZAxis { AxisMarks(values: texts.keys.sorted()) { m in AxisGridLine(); AxisValueLabel(m.as(Double.self).flatMap { texts[$0] } ?? "") } }
        .chartXAxisLabel(first?.across.first ?? "")
        .chartYAxisLabel(first?.up ?? "")
        .chartZAxisLabel(first?.across.last ?? "")
        .chart3DPose(Binding(get: { pose ?? saved }, set: { pose = $0; onTurn($0.azimuth.degrees, $0.inclination.degrees) }))
        // After an undo, the saved angle is the right one.
        .onChange(of: saved) { _, new in if let p = pose, abs(p.azimuth.degrees - new.azimuth.degrees) + abs(p.inclination.degrees - new.inclination.degrees) > 0.01 { pose = nil } }
    }
    private var saved: Chart3DPose {
        guard let a = graph.turn, let b = graph.tilt, a.isFinite, b.isFinite else { return .default }
        return Chart3DPose(azimuth: .degrees(a), inclination: .degrees(b))
    }
    private func marks(_ t: GraphTicks) -> some AxisContent {
        let texts = Dictionary(zip(t.values, t.texts), uniquingKeysWith: { a, _ in a })
        return AxisMarks(values: t.values) { m in AxisGridLine(); AxisValueLabel(m.as(Double.self).flatMap { texts[$0] } ?? "") }
    }
}

/// A graph for PDFs and thumbnails. Made on the main thread, because Swift Charts needs it, then drawn anywhere.
/// A picture, like the ink, and not lines: a PDF drops a whole curve if it goes too far out of view.
struct GraphPicture: @unchecked Sendable {
    private let image: UIImage

    @MainActor init?(_ g: Graph, _ readings: [ItemID: GraphReading], dark: Bool) {
        let f = g.frame.cg.size
        guard f.width >= 1, f.height >= 1, f.width.isFinite, f.height.isFinite else { return nil }
        let r = ImageRenderer(content: GraphPlot(graph: g, readings: readings, dark: dark, isPrinted: true).frame(width: f.width, height: f.height))
        r.scale = min(3, 4000 / max(f.width, f.height))
        guard let i = r.uiImage else { return nil }
        image = i
    }

    /// Draws into a frame, in page units.
    func draw(in f: CGRect, _ ctx: CGContext) {
        UIGraphicsPushContext(ctx)
        image.draw(in: f)
        UIGraphicsPopContext()
    }
}
