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

            var blocks: [OCRTextBlock] = []
            var qrURLs: [URL] = []
            var primaryError: Error?

            do {
                (blocks, qrURLs) = try Self.performPass(
                    on: image,
                    recognitionLevel: primaryLevel,
                    usesLanguageCorrection: primaryCorrection,
                    automaticallyDetectsLanguage: primaryAutoDetect,
                    recognitionLanguages: (!options.automaticLanguageDetection || options.fastRecognition) ? options.recognitionLanguages : [],
                    customWords: options.customWords,
                    detectQRCodes: options.detectQRCodes
                )
            } catch {
                primaryError = error
            }

            // Fallback 1: Accurate + automatic language detection when primary pass failed,
            // is empty, or has low confidence.
            if blocks.isEmpty || (options.fastRecognition && Self.hasLowConfidence(blocks, threshold: 0.72)) {
                if let (accurateBlocks, fallbackQR) = try? Self.performPass(
                    on: image,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: true,
                    recognitionLanguages: [],
                    customWords: options.customWords,
                    detectQRCodes: options.detectQRCodes && qrURLs.isEmpty
                ) {
                    if qrURLs.isEmpty { qrURLs = fallbackQR }
                    if !accurateBlocks.isEmpty &&
                        (blocks.isEmpty || Self.averageConfidence(accurateBlocks) >= Self.averageConfidence(blocks) - 0.05) {
                        blocks = accurateBlocks
                        primaryError = nil
                    } else if primaryError != nil {
                        primaryError = nil
                    }
                }
            }

            // Fallback 2: Padded + Lanczos-upscaled + Unsharp-Masked pass for low-quality,
            // blurry, pixelated, or tightly cropped text (helps distinguish E/F, O/0, dots, names).
            if blocks.isEmpty || Self.hasLowConfidence(blocks, threshold: 0.72),
               let enhanced = Self.upscaleAndSharpenForLowQuality(image) {
                if let (enhancedBlocks, _) = try? Self.performPass(
                    on: enhanced,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: false,
                    automaticallyDetectsLanguage: true,
                    recognitionLanguages: [],
                    customWords: [],
                    detectQRCodes: false
                ) {
                    if !enhancedBlocks.isEmpty &&
                        (blocks.isEmpty || Self.averageConfidence(enhancedBlocks) > Self.averageConfidence(blocks)) {
                        blocks = enhancedBlocks
                        primaryError = nil
                    } else if primaryError != nil {
                        primaryError = nil
                    }
                }
            }

            // Fallback 3–6: Multi-variant CoreImage preprocessing for wallpaper text,
            // light-on-dark, dark-on-colored, and low-contrast stylized fonts.
            if blocks.isEmpty {
                for variant in Self.wallpaperEnhancementVariants(for: image) {
                    if let (variantBlocks, _) = try? Self.performPass(
                        on: variant,
                        recognitionLevel: .accurate,
                        usesLanguageCorrection: false,
                        automaticallyDetectsLanguage: true,
                        recognitionLanguages: [],
                        customWords: [],
                        detectQRCodes: false
                    ) {
                        primaryError = nil
                        if !variantBlocks.isEmpty {
                            blocks = variantBlocks
                            break
                        }
                    }
                }
            }

            // Last-resort normalized sRGB padded pass if Vision rejected the raw CGImage format/size
            if blocks.isEmpty, let normalized = Self.normalizedSRGBImage(image) {
                if let (normBlocks, _) = try? Self.performPass(
                    on: normalized,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: false,
                    recognitionLanguages: options.recognitionLanguages.isEmpty ? ["en-US"] : options.recognitionLanguages,
                    customWords: [],
                    detectQRCodes: false
                ) {
                    primaryError = nil
                    blocks = normBlocks
                }
            }

            if let primaryError, blocks.isEmpty {
                throw primaryError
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

        // Sort deterministically top-to-bottom (Vision Y=1 is top, Y=0 is bottom);
        // TextFormatter.groupIntoRows handles same-line left-to-right grouping safely.
        blocks.sort { lhs, rhs in
            if lhs.boundingBox.midY != rhs.boundingBox.midY {
                return lhs.boundingBox.midY > rhs.boundingBox.midY
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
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

    private static func hasLowConfidence(_ blocks: [OCRTextBlock], threshold: Float) -> Bool {
        guard !blocks.isEmpty else { return true }
        return averageConfidence(blocks) < threshold || blocks.contains { $0.confidence < 0.55 }
    }

    private static func averageConfidence(_ blocks: [OCRTextBlock]) -> Float {
        guard !blocks.isEmpty else { return 0 }
        let total = blocks.reduce(Float(0)) { $0 + $1.confidence }
        return total / Float(blocks.count)
    }

    private static func upscaleAndSharpenForLowQuality(_ image: CGImage) -> CGImage? {
        let raw = CIImage(cgImage: image)
        var current = upscaleIfNeeded(padImage(raw, padding: 48), sourceWidth: image.width, sourceHeight: image.height)

        // Unsharp mask restores crisp character edges (helps distinguish E/F, O/0, dots)
        if let unsharp = CIFilter(name: "CIUnsharpMask") {
            unsharp.setValue(current, forKey: kCIInputImageKey)
            unsharp.setValue(1.5, forKey: kCIInputRadiusKey)
            unsharp.setValue(0.65, forKey: kCIInputIntensityKey)
            if let output = unsharp.outputImage {
                current = output
            }
        }

        if let contrast = applyColorAndSharpen(current, saturation: 1.0, contrast: 1.18, brightness: 0.0, sharpness: 0.5) {
            current = contrast
        }

        return sharedCIContext.createCGImage(current, from: current.extent)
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
        let targetExtent = image.extent.insetBy(dx: -padding, dy: -padding).integral
        return image.clampedToExtent().cropped(to: targetExtent)
    }

    private static func normalizedSRGBImage(_ image: CGImage) -> CGImage? {
        let pad = 32
        let width = max(64, image.width + pad * 2)
        let height = max(64, image.height + pad * 2)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        ctx.setFillColor(CGColor(gray: 0.5, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.draw(image, in: CGRect(x: pad, y: pad, width: image.width, height: image.height))
        return ctx.makeImage()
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
