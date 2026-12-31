// Ported to Swift from github.com/dawei7/professor-euler-math-recognition (recognizer/data.py and InkImage.kt).
//
// MIT License
//
// Copyright (c) 2026 David Schmid
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

import Foundation

/// Strokes drawn as the model was trained to see them: rows of pixels, ink 1 on 0.
/// Every number here must stay as it is there, or the model reads worse without saying so.
public struct InkImage: Hashable, Sendable {
    public let width, height: Int
    public let pixels: [Float]

    static let symbol = 28.0, maxHeight = 256.0, maxWidth = 1280.0, margin = 6.0, pen = 2.4

    /// Nil if there is no ink, or a point is not a number.
    public init?(_ strokes: [[Point]]) {
        let strokes = strokes.filter { !$0.isEmpty }
        guard let box = Rect(around: strokes.flatMap { $0 }),
              strokes.allSatisfy({ $0.allSatisfy { $0.x.isFinite && $0.y.isFinite } }) else { return nil }
        let across = max(box.width, 1e-6), down = max(box.height, 1e-6)
        guard across.isFinite, down.isFinite else { return nil }
        // The scale comes from the writing, so a short sum and a tall fraction show their symbols at the same size.
        let scale = min(Self.symbol / max(Self.symbolSize(strokes), 1e-6),
                        (Self.maxWidth - 2 * Self.margin) / across, (Self.maxHeight - 2 * Self.margin) / down)
        let w = Int((across * scale).rounded(.up)) + 12, h = max(Int((down * scale).rounded(.up)) + 12, 32)
        let top = (Double(h) - down * scale) / 2
        var image = [Double](repeating: 0, count: w * h)
        image.withUnsafeMutableBufferPointer { image in
            for s in strokes {
                let p = s.map { Point(($0.x - box.x) * scale + Self.margin, ($0.y - box.y) * scale + top) }
                if p.count == 1 { Self.draw(p[0], p[0], image, w, h) }
                for (a, b) in zip(p, p.dropFirst()) { Self.draw(a, b, image, w, h) }
            }
        }
        width = w
        height = h
        pixels = image.map(Float.init)
    }

    /// The middle value of the strokes' larger sides. Dots of one point do not count.
    static func symbolSize(_ strokes: [[Point]]) -> Double {
        let sizes = strokes.filter { $0.count > 1 }.compactMap { Rect(around: $0) }.map { max($0.width, $0.height) }.sorted()
        guard !sizes.isEmpty else { return 1 }
        let n = sizes.count
        return n % 2 == 1 ? sizes[n / 2] : (sizes[n / 2 - 1] + sizes[n / 2]) / 2
    }

    /// Each pixel's ink is how far its middle lies within a line of the pen's width with round ends.
    private static func draw(_ a: Point, _ b: Point, _ image: UnsafeMutableBufferPointer<Double>, _ w: Int, _ h: Int) {
        let r = pen / 2, dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
        let x0 = max(Int((min(a.x, b.x) - r - 1).rounded(.down)), 0), x1 = min(Int((max(a.x, b.x) + r + 1).rounded(.up)), w - 1)
        let y0 = max(Int((min(a.y, b.y) - r - 1).rounded(.down)), 0), y1 = min(Int((max(a.y, b.y) + r + 1).rounded(.up)), h - 1)
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 {
            let py = Double(y) + 0.5
            for x in x0...x1 {
                let px = Double(x) + 0.5
                let t = length > 0 ? min(max(((px - a.x) * dx + (py - a.y) * dy) / length, 0), 1) : 0
                let ex = px - (a.x + t * dx), ey = py - (a.y + t * dy)
                let c = min(r + 0.5 - (ex * ex + ey * ey).squareRoot(), 1)
                if c > image[y * w + x] { image[y * w + x] = c }
            }
        }
    }
}
