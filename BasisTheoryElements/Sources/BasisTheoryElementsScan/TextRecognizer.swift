import CoreGraphics
import Vision

enum TextRecognizer {
    /// The lines of text Vision reads inside the horizontal band at the centre of the
    /// frame, `bandHeight` of its height, with language correction off.
    static func lines(in handler: VNImageRequestHandler, bandHeight: CGFloat, cpuOnly: Bool = false) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.012
        request.regionOfInterest = CGRect(x: 0, y: (1 - bandHeight) / 2, width: 1, height: bandHeight)
        if cpuOnly { request.usesCPUOnly = true }
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first }
            .filter { $0.confidence >= 0.6 }.map(\.string)
    }
}
