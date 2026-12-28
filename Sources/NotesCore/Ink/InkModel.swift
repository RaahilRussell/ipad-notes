// Ported to Swift from github.com/dawei7/professor-euler-math-recognition (recognizer/vocab.py, recognizer/fast.py, Vocab.kt and MathReader.kt).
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

/// The model's tokens, in the order of its `vocab.json`.
public struct InkVocabulary: Hashable, Sendable {
    public static let pad = 0, begin = 1, end = 2, unknown = 3
    public let tokens: [String]
    public init(_ tokens: [String]) { self.tokens = tokens }
    public init(json: Data) throws { tokens = try JSONDecoder().decode([String].self, from: json) }

    /// The tokens up to the first end, without the marks that are not text.
    public func words(_ ids: [Int]) -> [String] {
        ids.prefix { $0 != Self.end }.filter { $0 != Self.pad && $0 != Self.begin }.map { tokens.indices.contains($0) ? tokens[$0] : "<unk>" }
    }
    public func decode(_ ids: [Int]) -> String { LatexTokens.join(words(ids)) }
    public func encode(_ latex: String) -> [Int] {
        let index = Dictionary(zip(tokens, tokens.indices), uniquingKeysWith: { a, _ in a })
        return [Self.begin] + LatexTokens.split(latex).map { index[$0] ?? Self.unknown } + [Self.end]
    }
}

/// The two halves of the model: the encoder once for a drawing, then the decoder once for each token.
/// Its owner makes sure it is used by one reading at a time, if it needs that.
public protocol InkModel: Sendable {
    /// What the encoder made of the drawing (`cross`).
    associatedtype Memory
    var layers: Int { get }
    var heads: Int { get }
    /// Numbers for each head, key and token (`dh`).
    var width: Int { get }
    func encode(_ image: InkImage) throws -> Memory
    /// `tokens` holds the last token of each beam. `past` has shape (layers, 2, beams, heads, position, width).
    /// Gives the log chances of the next token, (beams, vocabulary), and `past` with this token added.
    func step(_ tokens: [Int], position: Int, memory: Memory, past: [Float]) throws -> (chances: [Float], past: [Float])
}

public enum InkModelError: Error { case badOutput }

/// Follows the most likely few readings at once.
public struct BeamSearch: Sendable {
    public var beams, steps: Int
    public init(beams: Int = 5, steps: Int = 200) { self.beams = beams; self.steps = steps }

    public struct Result: Hashable, Sendable {
        /// Without the begin and end marks.
        public var ids: [Int]
        /// The log chance of each token, then of the end if it was reached.
        public var chances: [Double]
        public var score: Double
        public var isFinished: Bool
        /// Readings are ranked by this, so a long one is not worse just for being long.
        public var average: Double { score / Double(max(chances.count, 1)) }
    }
    private struct Beam { var ids: [Int], chances: [Double], score: Double, parent: Int }

    /// Every reading found, best first. The first is the one the original gives.
    public func run<M: InkModel>(_ model: M, _ image: InkImage) throws -> [Result] {
        guard beams > 0, steps > 0 else { return [] }
        let memory = try model.encode(image)
        var past: [Float] = [], done: [Result] = []
        var alive = [Beam(ids: [InkVocabulary.begin], chances: [], score: 0, parent: 0)]
        for t in 0..<steps {
            // The person may have gone on writing.
            try Task.checkCancellation()
            let (chances, next) = try model.step(alive.map { $0.ids.last! }, position: t, memory: memory, past: past)
            let size = chances.count / alive.count, block = model.heads * (t + 1) * model.width
            guard size > InkVocabulary.end, chances.count == size * alive.count, !chances.contains(where: \.isNaN),
                  next.count == model.layers * 2 * alive.count * block else { throw InkModelError.badOutput }

            var found: [Beam] = []
            for (n, b) in alive.enumerated() {
                let row = chances[(n * size)..<((n + 1) * size)]
                for id in Self.top(beams, of: row) {
                    let c = Double(row[row.startIndex + id])
                    found.append(Beam(ids: b.ids + [id], chances: b.chances + [c], score: b.score + c, parent: n))
                }
            }
            // The earlier one first when two are equal, as there.
            let ranked = found.indices.sorted { (found[$1].score, $0) < (found[$0].score, $1) }
            var kept: [Beam] = []
            for i in ranked {
                let c = found[i]
                if c.ids.last == InkVocabulary.end {
                    done.append(Result(ids: Array(c.ids.dropFirst().dropLast()), chances: c.chances, score: c.score, isFinished: true))
                } else { kept.append(c) }
                if kept.count == beams { break }
            }
            let count = alive.count
            alive = kept
            // The original divides by the length with the begin mark here, and without it below.
            guard let first = kept.first else { break }
            if done.count >= beams, done.map(\.average).max()! > first.score / Double(first.ids.count) { break }
            past = Self.select(next, kept.map(\.parent), of: count, layers: model.layers, block: block)
        }
        let open = alive.map { (Result(ids: Array($0.ids.dropFirst()), chances: $0.chances, score: $0.score, isFinished: false), $0.score / Double($0.ids.count)) }
        let all = done.map { ($0, $0.average) } + open
        return all.indices.sorted { (all[$1].1, $0) < (all[$0].1, $1) }.map { all[$0].0 }
    }

    /// The best few places, best first. The lower place first when two are equal.
    static func top(_ count: Int, of row: ArraySlice<Float>) -> [Int] {
        var best: [(Float, Int)] = []
        for (i, v) in row.enumerated() where best.count < count || v > best.last!.0 {
            best.insert((v, i), at: best.firstIndex { v > $0.0 } ?? best.count)
            if best.count > count { best.removeLast() }
        }
        return best.map(\.1)
    }

    /// The keys and values of the beams that go on, taken from those of all.
    static func select(_ past: [Float], _ parents: [Int], of count: Int, layers: Int, block: Int) -> [Float] {
        var out: [Float] = []
        out.reserveCapacity(layers * 2 * parents.count * block)
        for part in 0..<(layers * 2) {
            for p in parents { out += past[((part * count + p) * block)..<((part * count + p + 1) * block)] }
        }
        return out
    }
}

/// Draws the strokes, runs the model and turns its tokens into readings.
public struct ModelReader<Model: InkModel>: InkReader {
    let model: Model, vocabulary: InkVocabulary, search: BeamSearch
    public init(model: Model, vocabulary: InkVocabulary, search: BeamSearch = BeamSearch()) {
        self.model = model; self.vocabulary = vocabulary; self.search = search
    }
    public func read(_ strokes: [InkStroke]) throws -> [InkReading] {
        guard let image = InkImage(strokes.map { $0.points.map(\.point) }) else { return [] }
        return try search.run(model, image).map { r in
            // Not `words`, which could lose a token that is not text and leave the rest looking right.
            let tokens = zip(r.ids, r.chances).map { id, c in
                InkToken(id > InkVocabulary.end && vocabulary.tokens.indices.contains(id) ? vocabulary.tokens[id] : "<unk>", exp(c))
            }
            return InkReading(tokens, score: r.score, isFinished: r.isFinished)
        }
    }
}
