import UIKit
import Vision

/// Reads the text of a screenshot on the device (Vision, no network). Used to bring in the
/// numbers from Ajustes > Telefone > Contatos bloqueados, which apps cannot read directly.
enum ScreenshotTextReader {
    /// One line of text per recognized line, so the number extractor never joins two numbers.
    static func text(from data: Data) throws -> String {
        guard let image = UIImage(data: data)?.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Language correction "fixes" digits into words; numbers are all we want.
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let observations = request.results ?? []
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
