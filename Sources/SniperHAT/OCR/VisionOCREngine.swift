import CoreGraphics
import CoreImage
import Foundation
import Vision

final class VisionOCREngine: OCREngine, @unchecked Sendable {
    let name = "Apple Vision"

    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])

    private static let cachedLanguages: [String] = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
    }()

    static func supportedLanguages() -> [String] {
        cachedLanguages
    }

    func recognize(image: CGImage, options: OCROptions) async throws -> OCRResult {
        try await Task.detached(priority: .userInitiated) {
            let primaryLevel: VNRequestTextRecognitionLevel = options.fastRecognition ? .fast : .accurate
            let primaryCorrection = !options.fastRecognition
            let primaryAutoDetect = options.automaticLanguageDetection && !options.fastRecognition

            let (primaryBlocks, qrURLs) = try Self.performPass(
                on: image,
                recognitionLevel: primaryLevel,
                usesLanguageCorrection: primaryCorrection,
                automaticallyDetectsLanguage: primaryAutoDetect,
                recognitionLanguages: (!options.automaticLanguageDetection || options.fastRecognition) ? options.recognitionLanguages : [],
                customWords: options.customWords,
                detectQRCodes: options.detectQRCodes
            )

            var blocks = primaryBlocks

            // Fallback 1: If fast mode returned no text (or only very low-confidence noise),
            // retry with Accurate + automatic language detection so non-Latin scripts
            // (e.g. Japanese, Marathi/Devanagari, etc.) and stylized text are recognized.
            if blocks.isEmpty || (options.fastRecognition && blocks.allSatisfy { $0.confidence < 0.35 }) {
                let (accurateBlocks, _) = try Self.performPass(
                    on: image,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: true,
                    recognitionLanguages: [],
                    customWords: options.customWords,
                    detectQRCodes: false
                )
                if !accurateBlocks.isEmpty {
                    blocks = accurateBlocks
                }
            }

            // Fallback 2: If still empty (e.g., low-contrast text over a busy/dark wallpaper
            // or very small text), enhance contrast, sharpen, and upscale 2x before retrying.
            if blocks.isEmpty, let enhanced = Self.enhanceForWallpaperText(image) {
                let (enhancedBlocks, _) = try Self.performPass(
                    on: enhanced,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: true,
                    recognitionLanguages: [],
                    customWords: options.customWords,
                    detectQRCodes: false
                )
                if !enhancedBlocks.isEmpty {
                    blocks = enhancedBlocks
                }
            }

            let rawText = blocks.map(\.text).joined(separator: "\n")

            return OCRResult(
                rawText: rawText,
                blocks: blocks,
                detectedQRURLs: qrURLs,
                engineName: self.name
            )
        }.value
    }

    private static func performPass(
        on image: CGImage,
        recognitionLevel: VNRequestTextRecognitionLevel,
        usesLanguageCorrection: Bool,
        automaticallyDetectsLanguage: Bool,
        recognitionLanguages: [String],
        customWords: [String],
        detectQRCodes: Bool
    ) throws -> ([OCRTextBlock], [URL]) {
        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = recognitionLevel
        textRequest.usesLanguageCorrection = usesLanguageCorrection
        textRequest.automaticallyDetectsLanguage = automaticallyDetectsLanguage

        if !automaticallyDetectsLanguage, !recognitionLanguages.isEmpty {
            textRequest.recognitionLanguages = recognitionLanguages
        }
        if !customWords.isEmpty {
            textRequest.customWords = customWords
        }

        var requests: [VNRequest] = [textRequest]
        var qrRequest: VNDetectBarcodesRequest?
        if detectQRCodes {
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

        return (blocks, qrURLs)
    }

    private static func enhanceForWallpaperText(_ image: CGImage) -> CGImage? {
        var ciImage = CIImage(cgImage: image)

        // Upscale smaller selections so tiny or thin wallpaper text has enough pixel height
        if image.width < 1400 && image.height < 900 {
            if let scaleFilter = CIFilter(name: "CILanczosScaleTransform") {
                scaleFilter.setValue(ciImage, forKey: kCIInputImageKey)
                scaleFilter.setValue(2.0, forKey: kCIInputScaleKey)
                scaleFilter.setValue(1.0, forKey: kCIInputAspectRatioKey)
                if let output = scaleFilter.outputImage {
                    ciImage = output
                }
            }
        }

        if let contrastFilter = CIFilter(name: "CIColorControls") {
            contrastFilter.setValue(ciImage, forKey: kCIInputImageKey)
            contrastFilter.setValue(1.4, forKey: kCIInputContrastKey)
            contrastFilter.setValue(0.05, forKey: kCIInputBrightnessKey)
            if let output = contrastFilter.outputImage {
                ciImage = output
            }
        }

        if let sharpenFilter = CIFilter(name: "CISharpenLuminance") {
            sharpenFilter.setValue(ciImage, forKey: kCIInputImageKey)
            sharpenFilter.setValue(0.6, forKey: kCIInputSharpnessKey)
            if let output = sharpenFilter.outputImage {
                ciImage = output
            }
        }

        return sharedCIContext.createCGImage(ciImage, from: ciImage.extent)
    }
}
