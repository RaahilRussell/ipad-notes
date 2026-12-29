import NotesCore
import Vision

extension HandwritingReader {
    /// One line for each line of writing. The second-best reading is kept too, so that a search still finds it.
    static func read(_ image: CGImage) -> String? {
        let lines = (request(image) ?? []).flatMap { o in o.topCandidates(2).map(\.string) }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    /// The best reading, line by line from the top.
    static func lines(_ image: CGImage) -> [String] {
        (request(image) ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }.compactMap { $0.topCandidates(1).first?.string }
    }
    /// Where the words are, as parts of the picture from 0 to 1, measured from its top left.
    static func places(of words: SearchWords, in image: CGImage) -> [CGRect] {
        var all: [CGRect] = []
        for line in request(image) ?? [] {
            for c in line.topCandidates(2) {
                for r in words.ranges(in: c.string) {
                    guard let b = try? c.boundingBox(for: r)?.boundingBox else { continue }
                    let place = CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
                    // Both readings of a line usually have the same word.
                    if !all.contains(where: { $0.contains(CGPoint(x: place.midX, y: place.midY)) || place.contains(CGPoint(x: $0.midX, y: $0.midY)) }) { all.append(place) }
                }
            }
        }
        return all
    }
    private static func request(_ image: CGImage) -> [VNRecognizedTextObservation]? {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.usesLanguageCorrection = true
        guard (try? VNImageRequestHandler(cgImage: image).perform([r])) != nil else { return nil }
        return r.results
    }
}
