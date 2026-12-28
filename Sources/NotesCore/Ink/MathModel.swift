#if canImport(CoreML)
import CoreML
import Foundation

/// The ready-made reader in `App/Notes/MathReader`. Its README has the shapes and names used here.
/// Nothing is loaded until the first line is read, and the larger sizes only when a line needs them.
public final class MathModel: InkModel, @unchecked Sendable {
    /// Drawings this big or smaller go to this pair.
    private struct Size { let name: String, height: Int, width: Int }
    private static let sizes = [Size(name: "small", height: 96, width: 384), Size(name: "medium", height: 128, width: 768), Size(name: "large", height: 256, width: 1280)]
    static let beams = 5, words = 231, steps = 200

    private let encoder: URL, decoder: URL
    private let lock = NSLock()
    private var loaded: [String: (encoder: MLModel, decoder: MLModel)] = [:]

    /// Where the compiled models (`.mlmodelc`) are.
    public init(encoder: URL, decoder: URL) { self.encoder = encoder; self.decoder = decoder }

    public struct Memory { let cross, mask: MLMultiArray, decoder: MLModel }

    private func pair(_ size: Size) throws -> (encoder: MLModel, decoder: MLModel) {
        lock.lock()
        defer { lock.unlock() }
        if let p = loaded[size.name] { return p }
        let c = MLModelConfiguration()
        // The fastest here, and the closest to the original.
        c.computeUnits = .cpuOnly
        c.functionName = size.name
        let p = (try MLModel(contentsOf: encoder, configuration: c), try MLModel(contentsOf: decoder, configuration: c))
        loaded[size.name] = p
        return p
    }
    /// Loads the size most lines need, so the first answer comes sooner.
    public func warmUp() throws { _ = try pair(Self.sizes[0]) }

    public func encode(_ image: InkImage) throws -> Memory {
        guard let size = Self.sizes.first(where: { image.height <= $0.height && image.width <= $0.width }) else { throw InkModelError.badOutput }
        let models = try pair(size)
        let pixels = MLShapedArray<Float>(unsafeUninitializedShape: [1, 1, size.height, size.width]) { to, strides in
            to.initialize(repeating: 0)
            for y in 0..<image.height { for x in 0..<image.width { to[y * strides[2] + x * strides[3]] = image.pixels[y * image.width + x] } }
        }
        let out = try models.encoder.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "pixels": MLMultiArray(pixels), "size": Self.numbers([image.height, image.width]),
        ]))
        guard let cross = out.featureValue(for: "cross")?.multiArrayValue, let mask = out.featureValue(for: "cross_mask")?.multiArrayValue else { throw InkModelError.badOutput }
        return Memory(cross: cross, mask: mask, decoder: models.decoder)
    }

    public func step(_ tokens: [Int], parents: [Int], position: Int, memory: Memory, past: MLMultiArray?) throws -> (chances: [Float], past: MLMultiArray) {
        guard tokens.count <= Self.beams, position < Self.steps else { throw InkModelError.badOutput }
        func full(_ v: [Int]) -> [Int] { v + Array(repeating: 0, count: Self.beams - v.count) }
        let before = try past ?? {
            let p = try MLMultiArray(shape: [6, 5, 8, 200, 32], dataType: .float16)
            p.withUnsafeMutableBytes { bytes, _ in _ = bytes.initializeMemory(as: UInt8.self, repeating: 0) }
            return p
        }()
        let out = try memory.decoder.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "tokens": Self.numbers(full(tokens)), "parents": Self.numbers(full(parents)), "position": Self.numbers([position]),
            "cross": memory.cross, "cross_mask": memory.mask, "past": before,
        ]))
        guard let logp = out.featureValue(for: "logp")?.multiArrayValue, let next = out.featureValue(for: "past_out")?.multiArrayValue,
              logp.dataType == .float32, logp.shape == [5, 231] else { throw InkModelError.badOutput }
        // Its rows are padded.
        let row = logp.strides[0].intValue, column = logp.strides[1].intValue
        let chances = logp.withUnsafeBufferPointer(ofType: Float.self) { p in
            tokens.indices.flatMap { b in (0..<Self.words).map { p[b * row + $0 * column] } }
        }
        return (chances, next)
    }

    private static func numbers(_ v: [Int]) -> MLMultiArray { MLMultiArray(MLShapedArray<Int32>(scalars: v.map(Int32.init), shape: [v.count])) }
}

extension ModelReader where Model == MathModel {
    /// The reader in the app's bundle. Xcode compiles the two packages there.
    public init(bundle: Bundle) throws {
        func find(_ name: String, _ kind: String) throws -> URL {
            guard let u = bundle.url(forResource: name, withExtension: kind) else { throw InkModelError.missing(name + "." + kind) }
            return u
        }
        try self.init(encoder: find("MathEncoder", "mlmodelc"), decoder: find("MathDecoder", "mlmodelc"), vocabulary: find("vocab", "json"))
    }
    public init(encoder: URL, decoder: URL, vocabulary: URL) throws {
        let words = try InkVocabulary(json: Data(contentsOf: vocabulary))
        guard words.tokens.count == MathModel.words else { throw InkModelError.badOutput }
        self.init(model: MathModel(encoder: encoder, decoder: decoder), vocabulary: words, search: BeamSearch(beams: MathModel.beams, steps: MathModel.steps))
    }
}
#endif
