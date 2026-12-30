import NotesCore
import SwiftUI

/// The curved row of tools at the tip of the Pencil, as in Apple's own apps: more, color, tools, redo and undo.
/// Choosing something puts it away. Undo and redo stay, so one can go back several steps.
struct TipPalette: View {
    @Environment(AppState.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isCalm
    let session: Session, tip: CGPoint, isLeftHanded: Bool
    private enum Side { case tools, colors, more }
    private enum Slot: Hashable { case more, color, tool(Tool, WritingKind), redo, undo, back, pick(Int) }
    @State private var side = Side.tools
    @State private var isOut = false

    var body: some View {
        if side == .more {
            TipMenu(session: session, tip: tip)
        } else {
            GeometryReader { g in
                let area = g.frame(in: .global), at = CGPoint(x: tip.x - area.minX, y: tip.y - area.minY)
                let slots = self.slots
                let arc = TipArc(tip: Point(at), width: Double(g.size.width), height: Double(g.size.height), count: slots.count, isLeftHanded: isLeftHanded)
                ZStack {
                    band(arc)
                    tools(arc, slots)
                    ForEach(Array(slots.enumerated()), id: \.element) { i, s in
                        button(s, size: 46 * arc.scale).position(arc.place(i).cg)
                    }
                }
                // It grows out of the tip.
                .scaleEffect(isOut || isCalm ? 1 : 0.7, anchor: UnitPoint(x: at.x / max(g.size.width, 1), y: at.y / max(g.size.height, 1)))
                .opacity(isOut ? 1 : 0)
                .onAppear { withAnimation(.spring(duration: 0.22)) { isOut = true } }
            }
            .accessibilityElement(children: .contain).accessibilityLabel("Pencil Tools")
        }
    }

    // MARK: What is in it

    private var isDark: Bool { session.editor.page(session.current)?.isDark(app: scheme == .dark) ?? false }
    private var writes: Bool { app.tools.tool == .writing }
    private var slots: [Slot] {
        if side == .colors { return [.back] + app.tools.style.colors.indices.prefix(7).map { Slot.pick($0) } }
        // The pencil takes the pen's place while it is the one in use. All of them are under More.
        let pen = app.tools.kind == .pencil ? WritingKind.pencil : .pen
        return [.more, .color, .tool(.lasso, .pen), .tool(.writing, .highlighter), .tool(.writing, pen), .tool(.eraser, .pen), .redo, .undo]
    }
    private func isChosen(_ t: Tool, _ k: WritingKind) -> Bool { app.tools.tool == t && (t != .writing || app.tools.kind == k) }
    private func close() { app.canvas.tip = nil }

    @ViewBuilder private func button(_ s: Slot, size: CGFloat) -> some View {
        switch s {
        case .more: round("More Tools", "ellipsis", size) { side = .more }
        case .back: round("Back to Tools", "chevron.backward", size) { side = .tools }
        case .undo: round("Quick Undo", "arrow.uturn.backward", size, isOn: session.editor.canUndo) { app.undo(session) }
        case .redo: round("Quick Redo", "arrow.uturn.forward", size, isOn: session.editor.canRedo) { app.redo(session) }
        case .color:
            Button { side = .colors } label: {
                Circle().fill(ink(app.tools.kind)).padding(size * 0.2)
                    .background { Circle().strokeBorder(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center), lineWidth: 4 * size / 46).padding(size * 0.06) }
                    .frame(width: size, height: size).contentShape(Circle())
            }.buttonStyle(.plain).accessibilityLabel("Quick Color")
        case .pick(let i):
            let isPicked = i == app.tools.style.colorIndex
            Button {
                app.tools.style.pickColor(i)
                // A color is for writing with.
                app.tools.pick(.writing)
                close()
            } label: {
                Circle().fill(Color(uiColor: app.tools.style.colors[i].ui(dark: isDark))).overlay { Circle().stroke(Theme.small.opacity(0.4), lineWidth: 0.5) }.padding(size * 0.18)
                    .overlay { Circle().stroke(isPicked ? Theme.accent : .clear, lineWidth: 2).padding(size * 0.08) }
                    .frame(width: size, height: size).contentShape(Circle())
            }.buttonStyle(.plain).accessibilityLabel("Quick Color \(i + 1)").accessibilityAddTraits(isPicked ? .isSelected : [])
        case .tool(let t, let k):
            let name = t == .writing ? k.rawValue.capitalized : t.name
            // The tool itself is drawn below, because it sticks out of its button.
            Button {
                // The chosen one again: its thickness and the rest.
                if isChosen(t, k), t != .lasso { side = .more; return }
                if t == .writing { app.tools.kind = k } else { app.tools.pick(t) }
                close()
            } label: { Color.clear.frame(width: size, height: size).contentShape(Circle()) }
                .buttonStyle(.plain).accessibilityLabel("Quick " + name).accessibilityAddTraits(isChosen(t, k) ? .isSelected : [])
        }
    }
    private func round(_ name: String, _ symbol: String, _ size: CGFloat, isOn: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17 * size / 46, weight: .semibold)).foregroundStyle(Theme.text.opacity(isOn ? 1 : 0.35))
                .frame(width: size * 0.84, height: size * 0.84).background(Theme.small.opacity(0.16), in: Circle())
                .frame(width: size, height: size).contentShape(Circle())
        }.buttonStyle(.plain).disabled(!isOn).accessibilityLabel(name)
    }
    private func ink(_ k: WritingKind) -> Color { Color(uiColor: (app.tools.styles[k] ?? app.tools.style).color.ui(dark: isDark)) }

    // MARK: How it is drawn

    private func band(_ a: TipArc) -> some View {
        let shape = Path { p in
            p.addArc(center: a.center.cg, radius: CGFloat(a.radius), startAngle: .radians(a.angle(0)), endAngle: .radians(a.angle(a.count - 1)), clockwise: a.isOnLeft)
        }.strokedPath(StrokeStyle(lineWidth: CGFloat(a.thickness), lineCap: .round))
        // Between two buttons the Pencil must not write on the page below.
        return shape.fill(Theme.panel).shadow(color: .black.opacity(0.2), radius: 12, y: 4).contentShape(shape).onTapGesture {}.accessibilityHidden(true)
    }
    private func tools(_ a: TipArc, _ slots: [Slot]) -> some View {
        ZStack {
            ForEach(Array(slots.enumerated()), id: \.element) { i, s in
                if case .tool(let t, let k) = s {
                    let out = isChosen(t, k) ? TipArc.reach : -8
                    TipTool(tool: t, kind: k, ink: ink(k)).scaleEffect(a.scale)
                        .rotationEffect(.radians(a.angle(i) + .pi / 2))
                        .position(a.place(i, out: TipArc.thickness / 2 - Double(TipTool.length) / 2 + out).cg)
                }
            }
        }
        // They come out from under the inner edge.
        .mask {
            GeometryReader { g in
                Path { p in
                    let r = CGFloat(a.radius - a.thickness / 2), c = a.center.cg
                    p.addRect(CGRect(origin: .zero, size: g.size))
                    p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                }.fill(style: FillStyle(eoFill: true))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A pen, pencil, highlighter, eraser or lasso, seen from above, with its tip up.
private struct TipTool: View {
    static let length: CGFloat = 84
    let tool: Tool, kind: WritingKind, ink: Color
    private var width: CGFloat { tool == .eraser || (tool == .writing && kind == .highlighter) ? 24 : 18 }
    private var shell: some ShapeStyle {
        LinearGradient(colors: [Color(uiColor: UIColor(hex: 0xE2E0DD)), .white, Color(uiColor: UIColor(hex: 0xD2CFCB))], startPoint: .leading, endPoint: .trailing)
    }
    private var dark: Color { Color(uiColor: UIColor(hex: 0x3A3733)) }

    var body: some View {
        VStack(spacing: 0) {
            switch (tool, kind) {
            case (.eraser, _):
                UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8).fill(Color(uiColor: UIColor(hex: 0xE58F8A))).frame(height: 24)
                Rectangle().fill(dark.opacity(0.25)).frame(height: 3)
                barrel
            case (.lasso, _):
                Circle().strokeBorder(dark, style: StrokeStyle(lineWidth: 2, dash: [3.5, 2.5])).frame(width: 18, height: 18)
                Cone(top: 0.25).fill(dark).frame(height: 8)
                barrel
            case (_, .highlighter):
                Cone(top: 0.9, slant: 0.4).fill(ink).frame(width: 13, height: 13)
                Cone(top: 0.6).fill(shell).frame(height: 10)
                barrel
                Rectangle().fill(ink).frame(height: 8)
                barrel
            case (_, .pencil):
                Cone(top: 0.15).fill(ink).frame(width: 6, height: 7)
                Cone(top: 0.33).fill(Color(uiColor: UIColor(hex: 0xE6C79C))).frame(height: 15)
                barrel
                Rectangle().fill(ink).frame(height: 6)
                barrel
            default:
                Cone(top: 0.12).fill(ink).frame(width: 7, height: 9)
                Cone(top: 0.39).fill(dark).frame(height: 14)
                barrel
                Rectangle().fill(ink).frame(height: 6)
                barrel
            }
        }
        .frame(width: width, height: Self.length)
        .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)
    }
    private var barrel: some View { Rectangle().fill(shell) }
}

/// Narrow at the top, by a share of the width. The top can be cut at a slant.
private struct Cone: SwiftUI.Shape {
    let top: CGFloat
    var slant: CGFloat = 0
    func path(in r: CGRect) -> Path {
        let half = r.width * top / 2
        return Path { p in
            p.move(to: CGPoint(x: r.midX - half, y: r.minY + r.height * slant))
            p.addLine(to: CGPoint(x: r.midX + half, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}
