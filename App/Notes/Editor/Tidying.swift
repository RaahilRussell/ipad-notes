import NotesCore
import PencilKit
import UIKit

/// Makes new handwriting a little neater, with the strokes that were written.
enum Tidying {
    /// `isNew` says which strokes may move. `avoid` is where there is math. Nil if everything stays as it is.
    static func tidy(_ d: PKDrawing, size: CGSize, paper: Paper, avoid: [CGRect], isNew: (PKStroke) -> Bool) -> PKDrawing? {
        tidied(d, size: size, paper: paper, avoid: avoid, holdsLast: false, isNew: isNew).drawing
    }
    /// With `holdsLast`, the word written last stays as it is, because it may go on. `held` has its strokes, for the next time.
    static func tidied(_ d: PKDrawing, size: CGSize, paper: Paper, avoid: [CGRect], holdsLast: Bool, isNew: (PKStroke) -> Bool) -> (drawing: PKDrawing?, held: Set<Date>) {
        guard d.strokes.contains(where: isNew) else { return (nil, []) }
        let rows = joined(autoreleasepool { Spelling.read(d, size) }), signs = Set("=+×÷√<>|∫∑")
        var strokes = d.strokes, isChanged = false, held: Set<Date> = [], boxes = strokes.map(\.renderBounds)
        let last = holdsLast ? strokes.indices.filter { isNew(strokes[$0]) }.max { strokes[$0].path.creationDate < strokes[$1].path.creationDate } : nil
        func over(_ a: CGRect, _ b: CGRect) -> CGFloat { let i = a.intersection(b); return i.isNull ? 0 : i.width * i.height }
        for row in rows {
            if Task.isCancelled { return (nil, []) }
            // A row with a sum in it is left alone, and so is what does not look like words.
            if row.contains(where: { w in w.text.contains(where: signs.contains) || avoid.contains { $0.intersects(w.box) } }) { continue }
            let words = row.filter { w in !w.strokes.isEmpty && w.text.filter(\.isLetter).count * 3 >= w.text.count * 2 }
            guard words.contains(where: { $0.text.count > 1 }) else {
                // The first letter of a word.
                if let last, row.contains(where: { $0.strokes.contains(last) }) { held.formUnion(row.flatMap(\.strokes).filter { isNew(d.strokes[$0]) }.map { d.strokes[$0].path.creationDate }) }
                continue
            }
            let ink = words.map { $0.strokes.map { points(d.strokes[$0]) } }
            for (w, m) in zip(words, Tidy.moves(ink, rule: rule(paper, size))) where w.strokes.allSatisfy({ isNew(d.strokes[$0]) }) {
                if let last, w.strokes.contains(last) { held.formUnion(w.strokes.map { d.strokes[$0].path.creationDate }); continue }
                // H2O and dy/dx are not words.
                if w.text.contains(where: { $0.isNumber || "/^_".contains($0) }) { continue }
                let t = CGAffineTransform(a: m.a, b: m.b, c: -m.b, d: m.a, tx: m.dx, ty: m.dy)
                if !m.isNothing {
                    // Never onto something else: another word, a line under it, a drawing.
                    let old = w.strokes.reduce(CGRect.null) { $0.union(boxes[$1]) }, new = old.applying(t), own = Set(w.strokes), most = new.width * new.height * 0.02
                    if boxes.indices.contains(where: { !own.contains($0) && over(boxes[$0], new) > over(boxes[$0], old) + most }) { continue }
                }
                for n in w.strokes {
                    var s = smooth(strokes[n])
                    if !m.isNothing { s.transform = s.transform.concatenating(t) }
                    strokes[n] = s
                    boxes[n] = s.renderBounds
                    isChanged = true
                }
            }
        }
        return (isChanged ? PKDrawing(strokes: strokes) : nil, held)
    }
    /// Writing that goes up and down is read as two rows side by side. For the eye it is one.
    private static func joined(_ rows: [[Spelling.Word]]) -> [[Spelling.Word]] {
        func box(_ r: [Spelling.Word]) -> CGRect { r.reduce(CGRect.null) { $0.union($1.box) } }
        var out: [[Spelling.Word]] = []
        for row in rows.filter({ !$0.isEmpty }).sorted(by: { box($0).minX < box($1).minX }) {
            let b = box(row)
            let i = out.indices.first { n in
                let end = out[n].last!.box, high = min(end.height, row[0].box.height), first = row[0].box
                return b.minX > end.maxX - high * 0.3 && b.minX - end.maxX < high * 4 && min(end.maxY, first.maxY) - max(end.minY, first.minY) > high * 0.35
            }
            if let i { out[i] += row } else { out.append(row) }
        }
        return out
    }
    private static func points(_ s: PKStroke) -> [Point] {
        s.path.interpolatedPoints(by: .distance(1.5)).map { let p = $0.location.applying(s.transform); return Point(p.x, p.y) }
    }
    private static func smooth(_ s: PKStroke) -> PKStroke {
        // A partly erased stroke has a mask that belongs to its old shape.
        guard s.mask == nil, s.path.count > 4 else { return s }
        let old = Array(s.path), new = Tidy.smooth(Tidy.smooth(old.map { Point($0.location.x, $0.location.y) }, amount: 0.8), amount: 0.8)
        let made = zip(old, new).map { o, n in PKStrokePoint(location: CGPoint(x: n.x, y: n.y), timeOffset: o.timeOffset, size: o.size, opacity: o.opacity, force: o.force, azimuth: o.azimuth, altitude: o.altitude) }
        return PKStroke(ink: s.ink, path: PKStrokePath(controlPoints: made, creationDate: s.path.creationDate), transform: s.transform, mask: nil, randomSeed: s.randomSeed)
    }
    private static func rule(_ p: Paper, _ size: CGSize) -> (first: Double, step: Double)? {
        guard p.style == .lined else { return nil }
        let y = PaperPattern(p, size: PageSize(width: size.width, height: size.height)).lines.filter { $0.from.y == $0.to.y }.map(\.from.y).sorted()
        guard y.count > 2 else { return nil }
        return (y[1], y[2] - y[1])
    }
}
