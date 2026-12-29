import NotesCore
import PencilKit
import UIKit

// Adapted from OwlLuna's InkRestyle.swift. Copyright (c) 2024-2026 Owais Khan. MIT, see ThirdParty/OwlLuna/LICENSE.

/// Strokes with another color or width. Each one is made anew: the canvas keeps its old picture of a stroke it knows. Masks of partly erased strokes stay.
extension PKStroke {
    func colored(_ c: RGBA) -> PKStroke {
        let new = PKInk(ink.inkType, color: c.ui.withAlphaComponent(ink.color.cgColor.alpha))
        return PKStroke(ink: new, path: path, transform: transform, mask: mask, randomSeed: randomSeed)
    }
    func thickened(_ times: Double) -> PKStroke {
        // PencilKit draws these pens narrower than their points: a point 2 wide leaves no line at all.
        let rim: CGFloat = [.pen, .monoline, .fountainPen].contains(ink.inkType) ? 2 : 0, drawn: CGFloat = rim > 0 ? 2 : 1
        let widest = ((path.map(\.size.width).max() ?? 0) - rim) * drawn, scale = abs(transform.a * transform.d - transform.b * transform.c).squareRoot()
        let k = CGFloat(Geometry.widthFactor(times, from: Double(widest * scale)))
        guard k != 1 else { return self }
        let points = path.map { p -> PKStrokePoint in
            guard p.size.width > rim else { return p }
            let w = rim + k * (p.size.width - rim)
            return p.sized(CGSize(width: w, height: p.size.height * w / p.size.width))
        }
        // The mask hugs the old line, so it grows with it.
        let room = (k - 1) * widest / 2, mask = room > 0 ? mask.map { kept($0.grown(by: room), width: widest * k) } : mask
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: path.creationDate), transform: transform, mask: mask, randomSeed: randomSeed)
    }
    func transformed(_ t: CGAffineTransform) -> PKStroke {
        var s = self
        s.transform = s.transform.concatenating(t)
        return s
    }
    /// A grown mask without the gaps the eraser made across the line, which growing would close.
    private func kept(_ grown: UIBezierPath, width: CGFloat) -> UIBezierPath {
        let all = CGMutablePath(), last = CGFloat(path.count - 1)
        for r in visibleRanges {
            var p = path.interpolatedPoints(in: r, by: .distance(1)).map(\.location)
            let end = path.interpolatedPoint(at: r.upperBound).location
            if let l = p.last, hypot(l.x - end.x, l.y - end.y) > 0.01 { p.append(end) }
            // A dot has no direction, so it stays as it is.
            guard p.count > 1, let a = p.first, let z = p.last else { return grown }
            func beyond(_ from: CGPoint, _ to: CGPoint) -> CGPoint {
                let d = max(hypot(to.x - from.x, to.y - from.y), 0.001)
                return CGPoint(x: to.x + (to.x - from.x) / d * width, y: to.y + (to.y - from.y) / d * width)
            }
            // The round ends of the line itself were not erased.
            let first = beyond(p[1], a), after = beyond(p[p.count - 2], z)
            if r.lowerBound <= 0.01 { p.insert(first, at: 0) }
            if r.upperBound >= last - 0.01 { p.append(after) }
            let line = CGMutablePath()
            line.addLines(between: p)
            all.addPath(line.copy(strokingWithWidth: width + 6, lineCap: .butt, lineJoin: .round, miterLimit: 10))
        }
        return all.isEmpty ? grown : UIBezierPath(cgPath: grown.cgPath.intersection(all))
    }
    /// The parts of the path that were not erased. PencilKit moves the path but not the mask, so it is asked about the stroke where it was drawn.
    var visibleRanges: [ClosedRange<CGFloat>] {
        guard path.count > 0 else { return [] }
        guard mask != nil else { return [0...CGFloat(path.count - 1)] }
        var s = self
        s.transform = .identity
        return s.maskedPathRanges
    }
    /// Points of what is left of the stroke, in page units.
    func visiblePoints(every step: CGFloat) -> [Point] {
        visibleRanges.flatMap { path.interpolatedPoints(in: $0, by: .distance(step)).map { Point($0.location.applying(transform)) } }
    }
}

private extension PKStrokePoint {
    func sized(_ s: CGSize) -> PKStrokePoint {
        if #available(iOS 26.0, *) {
            return PKStrokePoint(location: location, timeOffset: timeOffset, size: s, opacity: opacity, force: force, azimuth: azimuth, altitude: altitude, secondaryScale: secondaryScale, threshold: threshold)
        }
        return PKStrokePoint(location: location, timeOffset: timeOffset, size: s, opacity: opacity, force: force, azimuth: azimuth, altitude: altitude, secondaryScale: secondaryScale)
    }
}
private extension UIBezierPath {
    func grown(by d: CGFloat) -> UIBezierPath {
        let shape = usesEvenOddFillRule ? cgPath.normalized(using: .evenOdd) : cgPath
        return UIBezierPath(cgPath: shape.union(shape.copy(strokingWithWidth: 2 * d, lineCap: .round, lineJoin: .round, miterLimit: 10)))
    }
}
extension UIView {
    /// Shows it elsewhere for now. `t` is in the units of the view around it, and moves or resizes.
    func show(by t: CGAffineTransform) {
        let c = center.applying(t)
        transform = CGAffineTransform(a: t.a, b: 0, c: 0, d: t.d, tx: c.x - center.x, ty: c.y - center.y)
    }
}

/// The menus for color and thickness.
enum StyleMenu {
    static func colors(_ all: [RGBA], other: (() -> Void)? = nil, _ pick: @escaping (RGBA) -> Void) -> UIMenu {
        UIMenu(title: "Color", children: all.enumerated().map { n, c in
            UIAction(title: "Color \(n + 1)", image: UIImage(systemName: "circle.fill")?.withTintColor(c.ui, renderingMode: .alwaysOriginal)) { _ in pick(c) }
        } + (other.map { f in [UIAction(title: "Other…", image: UIImage(systemName: "paintpalette")) { _ in f() }] } ?? []))
    }
    static func thickness(_ change: @escaping (Double) -> Void) -> UIMenu {
        UIMenu(title: "Thickness", children: [UIAction(title: "Thicker") { _ in change(1.5) }, UIAction(title: "Thinner") { _ in change(1 / 1.5) }])
    }
}
