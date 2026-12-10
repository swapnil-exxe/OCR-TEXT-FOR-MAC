import CoreGraphics
import Foundation
import Vision

final class VisionOCREngine: OCREngine, @unchecked Sendable {
    let name = "Apple Vision"

    private static let cachedLanguages: [String] = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        return (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
    }()

    static func supportedLanguages() -> [String] {
        cachedLanguages
    }

    func recognize(image: CGImage, options: OCROptions) async throws -> OCRResult {
        try await Task.detached(priority: .userInitiated) {
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = options.fastRecognition ? .fast : .accurate
            textRequest.usesLanguageCorrection = !options.fastRecognition
            textRequest.automaticallyDetectsLanguage = options.automaticLanguageDetection && !options.fastRecognition

            if (!options.automaticLanguageDetection || options.fastRecognition), !options.recognitionLanguages.isEmpty {
                textRequest.recognitionLanguages = options.recognitionLanguages
            }
            if !options.customWords.isEmpty {
                textRequest.customWords = options.customWords
            }

            var requests: [VNRequest] = [textRequest]
            var qrRequest: VNDetectBarcodesRequest?
            if options.detectQRCodes {
                let barcodeReq = VNDetectBarcodesRequest()
                barcodeReq.symbologies = [.qr]
                qrRequest = barcodeReq
                requests.append(barcodeReq)
            }

            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform(requests)
            } catch {
                throw OCREngineError.recognitionFailed(error.localizedDescription)
            }

            let observations = textRequest.results ?? []
            var blocks: [OCRTextBlock] = []
            blocks.reserveCapacity(observations.count)

            for observation in observations {
                guard let candidate = observation.topCandidates(1).first else { continue }
                let trimmed = candidate.string
                guard !trimmed.isEmpty else { continue }
                blocks.append(
                    OCRTextBlock(
                        text: trimmed,
                        boundingBox: observation.boundingBox,
                        confidence: candidate.confidence
                    )
                )
            }

            // Sort top-to-bottom (Vision Y=1 is top, Y=0 is bottom), then left-to-right
            blocks.sort { lhs, rhs in
                let yDiff = abs(lhs.boundingBox.midY - rhs.boundingBox.midY)
                let avgHeight = (lhs.boundingBox.height + rhs.boundingBox.height) * 0.5
                if yDiff < max(avgHeight * 0.5, 0.012) {
                    return lhs.boundingBox.minX < rhs.boundingBox.minX
                }
                return lhs.boundingBox.midY > rhs.boundingBox.midY
            }

            let rawText = blocks.map(\.text).joined(separator: "\n")

            var qrURLs: [URL] = []
            if let qrResults = qrRequest?.results {
                for qr in qrResults {
                    if let payload = qr.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                       let url = URL(string: payload),
                       let scheme = url.scheme?.lowercased(),
                       ["http", "https"].contains(scheme) {
                        qrURLs.append(url)
                    }
                }
            }

            return OCRResult(
                rawText: rawText,
                blocks: blocks,
                detectedQRURLs: qrURLs,
                engineName: self.name
            )
        }.value
    }
}
