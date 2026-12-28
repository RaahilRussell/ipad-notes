import Vision

extension HandwritingReader {
    /// One line for each line of writing. The second-best reading is kept too, so that a search still finds it.
    static func read(_ image: CGImage) -> String? {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.usesLanguageCorrection = true
        guard (try? VNImageRequestHandler(cgImage: image).perform([r])) != nil else { return nil }
        let lines = (r.results ?? []).flatMap { o in o.topCandidates(2).map(\.string) }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
