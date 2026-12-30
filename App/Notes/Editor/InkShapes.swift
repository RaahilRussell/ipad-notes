import PencilKit
import UIKit

/// Ink as filled outlines, so that it stays sharp at any size in a PDF.
/// PencilKit does not say how it draws, so the sizes here were measured from its own pictures.
enum InkShapes {
    /// What touches the paper: two round ends of one width, or an oval, turned by an angle.
    struct Nib {
        var long: CGFloat, thin: CGFloat, angle: CGFloat, isOval = true

        /// The point of the nib that is furthest in a direction.
        func edge(_ n: CGPoint) -> CGPoint {
            let u = CGPoint(x: cos(angle), y: sin(angle)), across = n.x * u.x + n.y * u.y, along = n.y * u.x - n.x * u.y
            if isOval {
                let k = max(hypot(long * across, thin * along), 1e-6), a = long * long * across / k, b = thin * thin * along / k
                return CGPoint(x: a * u.x - b * u.y, y: a * u.y + b * u.x)
            }
            // Along its flat side any point will do. Going over it gradually keeps the outline smooth.
            let a = (long - thin) * min(max(across * 20, -1), 1)
            return CGPoint(x: a * u.x + thin * n.x, y: a * u.y + thin * n.y)
        }
        /// The pens leave nothing where their points are 2 wide or less.
        var isEmpty: Bool { long < 0.03 }
        func add(at c: CGPoint, to p: CGMutablePath) {
            guard !isEmpty else { return }
            let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: angle)
            if isOval { return p.addEllipse(in: CGRect(x: -long, y: -thin, width: 2 * long, height: 2 * thin), transform: t) }
            p.addRoundedRect(in: CGRect(x: -long, y: -thin, width: 2 * long, height: 2 * thin), cornerWidth: thin, cornerHeight: thin, transform: t)
        }
    }

    /// The shape of a stroke on the page and how solid it is. Nil for ink with a grain, and for anything else that a plain shape cannot show.
    static func shape(_ s: PKStroke) -> (path: CGPath, alpha: CGFloat)? {
        let type = s.ink.inkType
        guard [.pen, .monoline, .fountainPen, .marker].contains(type), !s.path.isEmpty else { return nil }
        if #available(iOS 26.0, *), s.path.contains(where: { $0.threshold > 0 }) { return nil }
        func nib(_ p: PKStrokePoint) -> Nib {
            let w = p.size.width, h = p.size.height
            switch type {
            case .marker:
                let long = h * (0.42 + 0.0027 * (w + h)), thin = min(0.235 * w * min(pow(h / w, 0.4), 1.15), long)
                return Nib(long: long, thin: thin, angle: p.azimuth, isOval: false)
            case .fountainPen: return Nib(long: w - 2, thin: (w - 2) / 4, angle: p.azimuth)
            default: return Nib(long: w - 2, thin: w - 2, angle: 0)
            }
        }
        var points = Array(s.path.interpolatedPoints(by: .distance(0.5)))
        if let l = points.last?.location, let end = s.path.last?.location, hypot(l.x - end.x, l.y - end.y) > 0.01 { points.append(s.path.interpolatedPoint(at: CGFloat(s.path.count - 1))) }
        // PencilKit cuts the sides off a nib that is much flatter than it is wide.
        guard !points.isEmpty, points.allSatisfy({ $0.size.width > 0 && $0.size.height > 0 }), type == .marker || points.allSatisfy({ $0.size.height >= $0.size.width - 1 }) else { return nil }
        let path = outline(points.map(\.location), points.map(nib))
        var alpha: CGFloat = 1
        if type == .marker {
            // It lays down a little at each step, so a slow or wide line is more solid. One line gets one shade.
            var sum: CGFloat = 0
            for (i, p) in points.enumerated() {
                let a = points[max(i - 1, 0)].location, b = points[min(i + 1, points.count - 1)].location, d = max(hypot(b.x - a.x, b.y - a.y), 1e-6)
                let n = nib(p), e = n.edge(CGPoint(x: (b.x - a.x) / d, y: (b.y - a.y) / d)), dwell = (e.x * (b.x - a.x) + e.y * (b.y - a.y)) / d / n.long
                sum += p.opacity * (3.3 + 0.07 * p.size.width) * pow(min(max(dwell, 0), 1), 1.5)
            }
            alpha = 1 - exp(-sum / CGFloat(points.count))
        }
        return (placed(path, s), alpha)
    }
    /// Any stroke as one smooth line, also a pencil's, without its grain. For reading and for small pictures.
    static func plain(_ s: PKStroke) -> (path: CGPath, alpha: CGFloat)? {
        let points = Array(s.path.interpolatedPoints(by: .distance(1)))
        guard !points.isEmpty else { return nil }
        let nibs = points.map { let r = max(min($0.size.width, $0.size.height) * 0.45, 0.6); return Nib(long: r, thin: r, angle: 0) }
        return (placed(outline(points.map(\.location), nibs), s), 0.8)
    }
    private static func placed(_ whole: CGPath, _ s: PKStroke) -> CGPath {
        var path = whole
        // What was erased must not be left in the file, so it is cut away and not only hidden.
        if let m = s.mask { path = path.intersection(m.usesEvenOddFillRule ? m.cgPath.normalized(using: .evenOdd) : m.cgPath) }
        var t = s.transform
        return path.copy(using: &t) ?? path
    }

    /// Everything a nib touches on its way. All parts turn the same way round, so that where they lie on one another nothing is cut out.
    static func outline(_ c: [CGPoint], _ nibs: [Nib]) -> CGPath {
        let out = CGMutablePath(), last = c.count - 1
        nibs[0].add(at: c[0], to: out)
        guard last > 0 else { return out }
        nibs[last].add(at: c[last], to: out)
        var way: [CGPoint] = [], right: [CGPoint] = [], left: [CGPoint] = []
        for i in 0...last {
            let a = c[max(i - 1, 0)], b = c[min(i + 1, last)], d = hypot(b.x - a.x, b.y - a.y)
            let t = d > 1e-6 ? CGPoint(x: (b.x - a.x) / d, y: (b.y - a.y) / d) : way.last ?? CGPoint(x: 1, y: 0)
            // Where a round line gets wider, its sides touch the nib a little further back.
            let n = nibs[i], k = d > 1e-6 && n.long == n.thin ? min(max((nibs[min(i + 1, last)].long - nibs[max(i - 1, 0)].long) / d, -0.9), 0.9) : 0, out = (1 - k * k).squareRoot()
            let r = n.edge(CGPoint(x: -t.y * out - t.x * k, y: t.x * out - t.y * k)), l = n.edge(CGPoint(x: t.y * out - t.x * k, y: -t.x * out - t.y * k))
            way.append(t)
            right.append(CGPoint(x: c[i].x + r.x, y: c[i].y + r.y))
            left.append(CGPoint(x: c[i].x + l.x, y: c[i].y + l.y))
        }
        var stamped = 0, start = 0
        func stamp(_ i: Int) { if i > stamped, i < last { nibs[i].add(at: c[i], to: out); stamped = i } }
        func forward(_ p: [CGPoint], _ i: Int) -> Bool { (p[i + 1].x - p[i].x) * way[i].x + (p[i + 1].y - p[i].y) * way[i].y >= -1e-9 && way[i].x * way[i + 1].x + way[i].y * way[i + 1].y > 0.7 }
        for i in 0..<last where nibs[i].isEmpty || nibs[i + 1].isEmpty || !(forward(right, i) && forward(left, i)) {
            // Too sharp a turn for two smooth sides. The nib itself fills it.
            if i > start { stamp(start); ribbon(start, i) }
            stamp(i)
            stamp(i + 1)
            start = i + 1
        }
        if last > start { stamp(start); ribbon(start, last) }
        return out

        func ribbon(_ from: Int, _ to: Int) {
            var keep = [from]
            for i in from..<to where i > from {
                let k = keep.last!, turn = way[i].x * way[k].x + way[i].y * way[k].y, r = nibs[k].long, far = hypot(c[i].x - c[k].x, c[i].y - c[k].y)
                if turn < 0.985 || far > 12 || abs(nibs[i].long - r) > max(0.05 * r, 0.05) || abs(nibs[i].angle - nibs[k].angle) > 0.1 { keep.append(i) }
            }
            keep.append(to)
            func side(_ p: [CGPoint], _ order: [Int]) {
                /// Which way the side goes at a point, for each step along the list.
                func slope(_ i: Int) -> CGPoint {
                    let a = max(i - 1, from), b = min(i + 1, to), n = CGFloat(b - a)
                    return CGPoint(x: (p[b].x - p[a].x) / n, y: (p[b].y - p[a].y) / n)
                }
                for (i, j) in zip(order, order.dropFirst()) {
                    let k = CGFloat(j - i) / 3, a = slope(i), b = slope(j)
                    out.addCurve(to: p[j], control1: CGPoint(x: p[i].x + a.x * k, y: p[i].y + a.y * k), control2: CGPoint(x: p[j].x - b.x * k, y: p[j].y - b.y * k))
                }
            }
            out.move(to: left[from])
            side(left, keep)
            out.addLine(to: right[to])
            side(right, keep.reversed())
            out.closeSubpath()
        }
    }

    /// Draws ink into a PDF. Strokes that cannot be shapes are pictures, in their place among the others.
    /// With `isPlain` there are never any. The system can crash while such a picture is copied, as it did twice on 2026-12-29, so nothing that runs by itself may need one.
    static func draw(_ d: PKDrawing, in page: CGRect, dark: Bool, isPlain: Bool = false, wider: CGFloat = 0, _ ctx: CGContext) {
        var grainy: [PKStroke] = []
        func finish() {
            guard !grainy.isEmpty else { return }
            let some = PKDrawing(strokes: grainy), area = some.bounds.insetBy(dx: -2, dy: -2).intersection(page).integral
            grainy = []
            guard !area.isNull, area.width > 0, area.height > 0 else { return }
            UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent {
                // The system cannot make a picture with a side over 8192 dots.
                let i = some.image(from: area, scale: min(4, 8000 / max(area.width, area.height)))
                UIGraphicsPushContext(ctx)
                i.draw(in: area)
                UIGraphicsPopContext()
            }
        }
        ctx.saveGState()
        ctx.clip(to: page)
        for s in d.strokes {
            guard s.renderBounds.intersects(page) else { continue }
            guard let (path, alpha) = shape(s) ?? (isPlain ? plain(s) : nil) else { if !isPlain { grainy.append(s) }; continue }
            finish()
            let c = s.ink.color, full = c.cgColor.alpha, color = dark ? PKInkingTool.convertColor(c, from: .light, to: .dark) : c
            ctx.saveGState()
            // A highlighter leaves what is under it readable. On dark paper that would hide the highlighter itself.
            if s.ink.inkType == .marker, !dark { ctx.setBlendMode(.multiply) }
            ctx.setFillColor(color.withAlphaComponent(full * alpha).cgColor)
            ctx.addPath(path)
            if wider > 0 {
                ctx.setStrokeColor(color.withAlphaComponent(full * alpha).cgColor)
                ctx.setLineWidth(wider)
                ctx.setLineJoin(.round)
                ctx.drawPath(using: .fillStroke)
            } else { ctx.fillPath() }
            ctx.restoreGState()
        }
        finish()
        ctx.restoreGState()
    }
}
