import Foundation

/// Puts a word that was written anew where the old one was: as tall, on the same line, and no wider than there is room.
public enum WordFit {
    /// How far a word goes above and below its line, where a small letter such as x is 1 high.
    static func reach(_ word: String) -> (up: Double, down: Double) {
        let isTall = word.contains { $0.isUppercase || $0.isNumber || "bdfhklt".contains($0) }, isAlmost = word.contains { "ij".contains($0) }
        return (isTall ? 1.9 : isAlmost ? 1.6 : 1, word.contains { "gjpqy".contains($0) } ? 0.8 : 0)
    }
    /// The height of a small letter in a word, and where its line is.
    static func size(of word: String, in box: Rect) -> (small: Double, line: Double) {
        let r = reach(word), small = box.height / (r.up + r.down)
        return (small, box.maxY - r.down * small)
    }

    /// `strokes` say `new`. `old` was at `box`, and there is room up to `right`. Nil if it would not be readable there.
    public static func place(_ strokes: [[Point]], saying new: String, over old: String, at box: Rect, room right: Double) -> [[Point]]? {
        guard let b = Rect(around: strokes.flatMap { $0 }), b.height > 0, b.width > 0, box.height > 0 else { return nil }
        let from = size(of: new, in: b), to = size(of: old, in: box)
        let k = to.small / from.small
        // A letter more may take more room, but it never runs into the next word.
        let wide = b.width * k, most = max(box.width, right - box.x), squeeze = min(1, most / wide)
        guard k.isFinite, squeeze > 0.6 else { return nil }
        return strokes.map { $0.map { Point(box.x + ($0.x - b.x) * k * squeeze, to.line + ($0.y - from.line) * k) } }
    }
}
