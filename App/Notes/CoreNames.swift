import NotesCore
import PencilKit
import SwiftUI

// Apple has its own Point, Rect and Shape. These names say which ones we mean.
typealias Point = NotesCore.Point
typealias Rect = NotesCore.Rect
typealias Page = NotesCore.Page
typealias PageShape = NotesCore.Shape
typealias Session = DocumentSession<PKDrawing>
typealias Model = NotesModel<PKDrawing>

extension Point {
    init(_ p: CGPoint) { self.init(Double(p.x), Double(p.y)) }
    var cg: CGPoint { CGPoint(x: x, y: y) }
}
extension Rect {
    init(_ r: CGRect) { self.init(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height)) }
    var cg: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}
extension PageSize { var cg: CGSize { CGSize(width: width, height: height) } }

extension RGBA {
    var ui: UIColor { UIColor(red: red, green: green, blue: blue, alpha: alpha) }
    var color: Color { Color(red: red, green: green, blue: blue, opacity: alpha) }
    init(_ c: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(Double(r), Double(g), Double(b), Double(a))
    }
    /// On dark paper, PencilKit lightens ink. This gives other things the same color.
    func ui(dark: Bool) -> UIColor { dark ? PKInkingTool.convertColor(ui, from: .light, to: .dark) : ui }
}

extension InkCodec where Drawing == PKDrawing {
    static var pencilKit: InkCodec { InkCodec(decode: { try? PKDrawing(data: $0) }, encode: { $0.dataRepresentation() }, holds: { new, old in
        // A few strokes erased are not worth a version, or many small changes would push out the ones that matter.
        let there = Set(new.strokes.map(\.path.creationDate))
        return old.strokes.filter { !there.contains($0.path.creationDate) }.count <= max(min(3, old.strokes.count / 4), old.strokes.count / 10)
    }) }
}
