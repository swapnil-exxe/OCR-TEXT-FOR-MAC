import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

final class VisionOCREngine: OCREngine, @unchecked Sendable {
    let name = "Apple Vision"

    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
    private static let accurateStateLock = NSLock()
    private static var accurateDisabledForSession = false

    private static var isAccurateDisabled: Bool {
        accurateStateLock.lock()
        defer { accurateStateLock.unlock() }
        return accurateDisabledForSession
    }

    private static func markAccurateDisabled() {
        accurateStateLock.lock()
        accurateDisabledForSession = true
        accurateStateLock.unlock()
    }

    private static let cachedLanguages: [String] = {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
    }()

    static func supportedLanguages() -> [String] {
        cachedLanguages
    }

    func recognize(image: CGImage, options: OCROptions) async throws -> OCRResult {
        guard image.width >= 4 && image.height >= 4 else {
            throw OCREngineError.invalidImage
        }
        return try await Task.detached(priority: .userInitiated) {
            let quality = Self.assessImageQuality(image)
            let accurateAllowed = !Self.isAccurateDisabled
            let useFastPrimary = !accurateAllowed || (options.fastRecognition && !quality.isTiny && !quality.isLowContrast)
            let primaryLevel: VNRequestTextRecognitionLevel = useFastPrimary ? .fast : .accurate
            let primaryCorrection = !useFastPrimary
            let preferredLangs = options.recognitionLanguages.isEmpty ? ["en-US"] : options.recognitionLanguages

            var blocks: [OCRTextBlock] = []
            var qrURLs: [URL] = []
            var primaryError: Error?
            var usedHighAccuracyRetry = !useFastPrimary && options.fastRecognition
            var accurateEngineFailed = !accurateAllowed

            do {
                (blocks, qrURLs) = try Self.performPass(
                    on: image,
                    recognitionLevel: primaryLevel,
                    usesLanguageCorrection: primaryCorrection,
                    automaticallyDetectsLanguage: false,
                    recognitionLanguages: preferredLangs,
                    customWords: options.customWords,
                    detectQRCodes: options.detectQRCodes
                )
            } catch {
                primaryError = error
                if primaryLevel == .accurate {
                    accurateEngineFailed = true
                    Self.markAccurateDisabled()
                }
            }

            // Fallback 1: Accurate pass using configured language when primary pass is empty,
            // overall confidence is low (< 0.72), or any block is uncertain (< 0.50).
            if !accurateEngineFailed && (blocks.isEmpty || (useFastPrimary && Self.hasLowConfidence(blocks, threshold: 0.72))) {
                usedHighAccuracyRetry = true
                do {
                    let (accurateBlocks, fallbackQR) = try Self.performPass(
                        on: image,
                        recognitionLevel: .accurate,
                        usesLanguageCorrection: true,
                        automaticallyDetectsLanguage: false,
                        recognitionLanguages: preferredLangs,
                        customWords: options.customWords,
                        detectQRCodes: options.detectQRCodes && qrURLs.isEmpty
                    )
                    if qrURLs.isEmpty { qrURLs = fallbackQR }
                    if Self.isBetterCandidate(accurateBlocks, than: blocks) {
                        blocks = accurateBlocks
                        primaryError = nil
                    } else if primaryError != nil {
                        primaryError = nil
                    }
                } catch {
                    accurateEngineFailed = true
                    Self.markAccurateDisabled()
                }
            }

            // Fallback 2: Upscaled + sharpened pass for blurry/low-res/tightly-cropped text
            if !accurateEngineFailed && (blocks.isEmpty || Self.averageConfidence(blocks) < 0.65),
               let enhanced = Self.upscaleAndSharpenForLowQuality(image) {
                usedHighAccuracyRetry = true
                do {
                    let (enhancedBlocks, _) = try Self.performPass(
                        on: enhanced,
                        recognitionLevel: .accurate,
                        usesLanguageCorrection: false,
                        automaticallyDetectsLanguage: false,
                        recognitionLanguages: preferredLangs,
                        customWords: options.customWords,
                        detectQRCodes: false
                    )
                    if Self.isBetterCandidate(enhancedBlocks, than: blocks) {
                        blocks = enhancedBlocks
                        primaryError = nil
                    } else if primaryError != nil {
                        primaryError = nil
                    }
                } catch {
                    accurateEngineFailed = true
                    Self.markAccurateDisabled()
                }
            }

            // Fallback 3 (only when STILL empty): auto-detect non-Latin scripts (e.g. Marathi, Japanese)
            if !accurateEngineFailed && blocks.isEmpty && options.automaticLanguageDetection {
                usedHighAccuracyRetry = true
                if let (autoBlocks, _) = try? Self.performPass(
                    on: image,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: true,
                    recognitionLanguages: [],
                    customWords: options.customWords,
                    detectQRCodes: false
                ), !autoBlocks.isEmpty {
                    blocks = autoBlocks
                    primaryError = nil
                }
            }

            // Fallback 4 (only when STILL empty): deskew tilted image
            if !accurateEngineFailed && blocks.isEmpty, let deskewed = Self.deskewedImageIfNeeded(image) {
                usedHighAccuracyRetry = true
                if let (deskewedBlocks, _) = try? Self.performPass(
                    on: deskewed,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: options.automaticLanguageDetection,
                    recognitionLanguages: options.automaticLanguageDetection ? [] : preferredLangs,
                    customWords: options.customWords,
                    detectQRCodes: false
                ), !deskewedBlocks.isEmpty {
                    blocks = deskewedBlocks
                    primaryError = nil
                }
            }

            // Fallback 5–8 (only when STILL empty): wallpaper contrast/invert variants
            if !accurateEngineFailed && blocks.isEmpty {
                usedHighAccuracyRetry = true
                for variant in Self.wallpaperEnhancementVariants(for: image) {
                    if let (variantBlocks, _) = try? Self.performPass(
                        on: variant,
                        recognitionLevel: .accurate,
                        usesLanguageCorrection: false,
                        automaticallyDetectsLanguage: options.automaticLanguageDetection,
                        recognitionLanguages: options.automaticLanguageDetection ? [] : preferredLangs,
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

            // Last-resort normalized sRGB padded pass (and .fast fallback if .accurate hit an E5RT/ANE error)
            if !accurateEngineFailed && blocks.isEmpty, let normalized = Self.normalizedSRGBImage(image) {
                usedHighAccuracyRetry = true
                if let (normBlocks, _) = try? Self.performPass(
                    on: normalized,
                    recognitionLevel: .accurate,
                    usesLanguageCorrection: true,
                    automaticallyDetectsLanguage: false,
                    recognitionLanguages: preferredLangs,
                    customWords: [],
                    detectQRCodes: false
                ) {
                    primaryError = nil
                    blocks = normBlocks
                }
            }

            if blocks.isEmpty && (primaryLevel == .accurate || accurateEngineFailed) {
                if let (fastFallbackBlocks, fastQR) = try? Self.performPass(
                    on: image,
                    recognitionLevel: .fast,
                    usesLanguageCorrection: false,
                    automaticallyDetectsLanguage: false,
                    recognitionLanguages: preferredLangs,
                    customWords: options.customWords,
                    detectQRCodes: options.detectQRCodes && qrURLs.isEmpty
                ) {
                    if qrURLs.isEmpty { qrURLs = fastQR }
                    primaryError = nil
                    blocks = fastFallbackBlocks
                }
            }

            // If Apple Vision .accurate failed (e.g. E5RT/ANE error) and .fast has low confidence or missed text,
            // use local Tesseract 5 (if installed) via in-memory stdin PNG (no disk writes).
            if accurateEngineFailed && (blocks.isEmpty || Self.averageConfidence(blocks) < 0.65),
               preferredLangs.first?.hasPrefix("en") == true,
               let tessBlocks = Self.tryLocalTesseractFallback(image: image),
               !tessBlocks.isEmpty {
                blocks = tessBlocks
                primaryError = nil
            }

            if let primaryError, blocks.isEmpty {
                throw primaryError
            }

            let rawText = blocks.map(\.text).joined(separator: "\n")

            return OCRResult(
                rawText: rawText,
                blocks: blocks,
                detectedQRURLs: qrURLs,
                engineName: self.name,
                usedHighAccuracyRetry: usedHighAccuracyRetry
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

    private struct ImageQualityAssessment {
        let isTiny: Bool
        let isLowContrast: Bool
    }

    private static func isBetterCandidate(_ candidate: [OCRTextBlock], than current: [OCRTextBlock]) -> Bool {
        guard !candidate.isEmpty else { return false }
        if current.isEmpty { return true }

        let candAvg = Double(averageConfidence(candidate))
        let currAvg = Double(averageConfidence(current))
        // Do not replace a readable result with pure low-confidence noise
        if candAvg < 0.25 && currAvg >= 0.40 {
            return false
        }

        let candChars = candidate.reduce(0) { $0 + $1.text.filter { !$0.isWhitespace }.count }
        let currChars = current.reduce(0) { $0 + $1.text.filter { !$0.isWhitespace }.count }
        let candScore = Double(candChars) * max(candAvg, 0.1)
        let currScore = Double(currChars) * max(currAvg, 0.1)
        return candScore > currScore * 1.02 || (candChars == currChars && candAvg > currAvg)
    }

    private static func assessImageQuality(_ image: CGImage) -> ImageQualityAssessment {
        let isTiny = image.width < 220 || image.height < 64
        let sampleSize = 32
        guard let graySpace = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2),
              let ctx = CGContext(
                  data: nil,
                  width: sampleSize,
                  height: sampleSize,
                  bitsPerComponent: 8,
                  bytesPerRow: sampleSize,
                  space: graySpace,
                  bitmapInfo: CGImageAlphaInfo.none.rawValue
              ),
              let data = ctx.data else {
            return ImageQualityAssessment(isTiny: isTiny, isLowContrast: false)
        }

        ctx.interpolationQuality = .low
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        let count = sampleSize * sampleSize
        let ptr = data.bindMemory(to: UInt8.self, capacity: count)
        var sum = 0.0
        for i in 0..<count {
            sum += Double(ptr[i])
        }
        let mean = sum / Double(count)

        var varianceSum = 0.0
        var edgeSum = 0.0
        for y in 0..<sampleSize {
            for x in 0..<sampleSize {
                let v = Double(ptr[y * sampleSize + x])
                let diff = v - mean
                varianceSum += diff * diff
                if x + 1 < sampleSize {
                    edgeSum += abs(v - Double(ptr[y * sampleSize + (x + 1)]))
                }
            }
        }
        let stdDev = sqrt(varianceSum / Double(count))
        let edgeEnergy = edgeSum / Double(sampleSize * (sampleSize - 1))
        return ImageQualityAssessment(isTiny: isTiny, isLowContrast: stdDev < 22.0 || edgeEnergy < 6.5)
    }

    private static func deskewedImageIfNeeded(_ image: CGImage) -> CGImage? {
        let horizonReq = VNDetectHorizonRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([horizonReq])) != nil,
              let obs = horizonReq.results?.first,
              obs.confidence >= 0.4 else {
            return nil
        }
        let angle = obs.angle // radians
        let absDegrees = abs(angle) * 180.0 / .pi
        guard absDegrees >= 1.5 && absDegrees <= 25.0 else { return nil }

        let ciImage = CIImage(cgImage: image)
        guard let straighten = CIFilter(name: "CIStraightenFilter") else { return nil }
        straighten.setValue(ciImage, forKey: kCIInputImageKey)
        straighten.setValue(-angle, forKey: kCIInputAngleKey)
        guard let output = straighten.outputImage else { return nil }
        return sharedCIContext.createCGImage(output, from: output.extent.integral)
    }

    private static func tryLocalTesseractFallback(image: CGImage) -> [OCRTextBlock]? {
        let candidates = ["/opt/homebrew/bin/tesseract", "/usr/local/bin/tesseract"]
        guard let binary = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return nil
        }
        let pngData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(pngData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = ["stdin", "stdout", "--oem", "1", "--psm", "6", "-l", "eng", "--loglevel", "OFF"]
        let inPipe = Pipe()
        let outPipe = Pipe()
        process.standardInput = inPipe
        process.standardOutput = outPipe
        process.standardError = Pipe()

        do {
            try process.run()
            inPipe.fileHandleForWriting.write(pngData as Data)
            try? inPipe.fileHandleForWriting.close()
            let outputData = outPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let text = String(data: outputData, encoding: .utf8) else {
                return nil
            }
            let lines = text
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard !lines.isEmpty else { return nil }
            let step = 1.0 / Double(max(lines.count, 1))
            return lines.enumerated().map { idx, line in
                let y = max(0, 1.0 - Double(idx + 1) * step)
                return OCRTextBlock(
                    text: line,
                    boundingBox: CGRect(x: 0.02, y: y, width: 0.96, height: step * 0.8),
                    confidence: 0.80
                )
            }
        } catch {
            return nil
        }
    }
}
