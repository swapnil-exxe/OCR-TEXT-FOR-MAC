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

            // Fallback 1: Accurate + automatic language detection (rescues non-Latin scripts
            // like Marathi/Devanagari, Japanese, etc., and low-confidence fast misses).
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

            // Fallback 2: Padded + upscaled original WITHOUT language correction
            // (rescues tight crops, single names/proper nouns, and stylized display fonts).
            if blocks.isEmpty, let padded = Self.padAndUpscale(CIImage(cgImage: image), sourceWidth: image.width, sourceHeight: image.height) {
                let (paddedBlocks, _) = try Self.performPass(
                    on: padded,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: false,
                    automaticallyDetectsLanguage: true,
                    recognitionLanguages: [],
                    customWords: options.customWords,
                    detectQRCodes: false
                )
                if !paddedBlocks.isEmpty {
                    blocks = paddedBlocks
                }
            }

            // Fallback 3–6: Multi-variant CoreImage preprocessing for wallpaper text,
            // light-on-dark, dark-on-colored, and low-contrast stylized fonts.
            if blocks.isEmpty {
                for variant in Self.wallpaperEnhancementVariants(for: image) {
                    let (variantBlocks, _) = try Self.performPass(
                        on: variant,
                        recognitionLevel: .accurate,
                        usesLanguageCorrection: false,
                        automaticallyDetectsLanguage: true,
                        recognitionLanguages: [],
                        customWords: options.customWords,
                        detectQRCodes: false
                    )
                    if !variantBlocks.isEmpty {
                        blocks = variantBlocks
                        break
                    }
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
        textRequest.minimumTextHeight = 0.0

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

    private static func padAndUpscale(_ input: CIImage, sourceWidth: Int, sourceHeight: Int) -> CGImage? {
        let base = padImage(input, padding: 48)
        let scaled = upscaleIfNeeded(base, sourceWidth: sourceWidth, sourceHeight: sourceHeight)
        return sharedCIContext.createCGImage(scaled, from: scaled.extent)
    }

    private static func wallpaperEnhancementVariants(for image: CGImage) -> [CGImage] {
        let raw = CIImage(cgImage: image)
        let base = upscaleIfNeeded(padImage(raw, padding: 48), sourceWidth: image.width, sourceHeight: image.height)

        var results: [CGImage] = []

        // Variant 1: High-contrast grayscale + sharpen (dark text on textured/colored wallpaper)
        if let gray1 = applyColorAndSharpen(base, saturation: 0.0, contrast: 2.2, brightness: 0.0, sharpness: 0.8) {
            if let cg1 = sharedCIContext.createCGImage(gray1, from: gray1.extent) {
                results.append(cg1)
            }
            // Variant 2: Inverted high-contrast grayscale (light/white text on dark/colorful wallpaper)
            if let inv1 = invert(gray1), let cg2 = sharedCIContext.createCGImage(inv1, from: inv1.extent) {
                results.append(cg2)
            }
        }

        // Variant 3: Strong B&W contrast boost (subtle/low-contrast or stylized display fonts)
        if let gray2 = applyColorAndSharpen(base, saturation: 0.0, contrast: 4.0, brightness: 0.0, sharpness: 1.0) {
            if let cg3 = sharedCIContext.createCGImage(gray2, from: gray2.extent) {
                results.append(cg3)
            }
            // Variant 4: Inverted strong B&W contrast boost
            if let inv2 = invert(gray2), let cg4 = sharedCIContext.createCGImage(inv2, from: inv2.extent) {
                results.append(cg4)
            }
        }

        return results
    }

    private static func padImage(_ image: CIImage, padding: CGFloat) -> CIImage {
        let targetExtent = image.extent.insetBy(dx: -padding, dy: -padding)
        return image.clampedToExtent().cropped(to: targetExtent)
    }

    private static func upscaleIfNeeded(_ image: CIImage, sourceWidth: Int, sourceHeight: Int) -> CIImage {
        guard sourceWidth < 1400 && sourceHeight < 900 else { return image }
        let scale: Double = (sourceWidth < 500 || sourceHeight < 200) ? 2.5 : 2.0
        guard let scaleFilter = CIFilter(name: "CILanczosScaleTransform") else { return image }
        scaleFilter.setValue(image, forKey: kCIInputImageKey)
        scaleFilter.setValue(scale, forKey: kCIInputScaleKey)
        scaleFilter.setValue(1.0, forKey: kCIInputAspectRatioKey)
        return scaleFilter.outputImage ?? image
    }

    private static func applyColorAndSharpen(
        _ image: CIImage,
        saturation: Double,
        contrast: Double,
        brightness: Double,
        sharpness: Double
    ) -> CIImage? {
        var current = image
        if let colorFilter = CIFilter(name: "CIColorControls") {
            colorFilter.setValue(current, forKey: kCIInputImageKey)
            colorFilter.setValue(saturation, forKey: kCIInputSaturationKey)
            colorFilter.setValue(contrast, forKey: kCIInputContrastKey)
            colorFilter.setValue(brightness, forKey: kCIInputBrightnessKey)
            if let output = colorFilter.outputImage {
                current = output
            }
        }
        if let sharpenFilter = CIFilter(name: "CISharpenLuminance") {
            sharpenFilter.setValue(current, forKey: kCIInputImageKey)
            sharpenFilter.setValue(sharpness, forKey: kCIInputSharpnessKey)
            if let output = sharpenFilter.outputImage {
                current = output
            }
        }
        return current
    }

    private static func invert(_ image: CIImage) -> CIImage? {
        guard let invertFilter = CIFilter(name: "CIColorInvert") else { return nil }
        invertFilter.setValue(image, forKey: kCIInputImageKey)
        return invertFilter.outputImage
    }
}
