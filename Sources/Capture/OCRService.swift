import Foundation
import Vision

final class OCRService {
    static let shared = OCRService()

    private let queue = DispatchQueue(label: "com.local.PasteClone.ocr", qos: .utility)

    func recognizeAndUpdate(itemID: String, imagePath: String) {
        queue.async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            let url = URL(fileURLWithPath: imagePath)
            let handler = VNImageRequestHandler(url: url, options: [:])
            do {
                try handler.perform([request])
            } catch {
                fputs("[PasteClone][ocr] failed: \(error.localizedDescription)\n", stderr)
                return
            }

            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            Database.shared.updateOCR(itemID: itemID, ocrText: text)
        }
    }
}
