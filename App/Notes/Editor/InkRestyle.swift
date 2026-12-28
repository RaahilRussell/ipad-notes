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
        let room = (k - 1) * widest / 2, mask = room > 0 ? mask.map { $0.grown(by: room) } : mask
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: path.creationDate), transform: transform, mask: mask, randomSeed: randomSeed)
    }
    func transformed(_ t: CGAffineTransform) -> PKStroke {
        var s = self
        s.transform = s.transform.concatenating(t)
        return s
    }
    /// Points of what is left of the stroke, in page units.
    func visiblePoints(every step: CGFloat) -> [Point] {
        maskedPathRanges.flatMap { path.interpolatedPoints(in: $0, by: .distance(step)).map { Point($0.location.applying(transform)) } }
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
    static func colors(_ all: [RGBA], _ pick: @escaping (RGBA) -> Void) -> UIMenu {
        UIMenu(title: "Color", children: all.enumerated().map { n, c in
            UIAction(title: "Color \(n + 1)", image: UIImage(systemName: "circle.fill")?.withTintColor(c.ui, renderingMode: .alwaysOriginal)) { _ in pick(c) }
        })
    }
    static func thickness(_ change: @escaping (Double) -> Void) -> UIMenu {
        UIMenu(title: "Thickness", children: [UIAction(title: "Thicker") { _ in change(1.5) }, UIAction(title: "Thinner") { _ in change(1 / 1.5) }])
    }
}
