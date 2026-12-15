import CoreGraphics
import Foundation

struct OCRTextBlock: Sendable, Equatable {
    let text: String
    /// Normalized bounding box in Vision coordinates (origin bottom-left, 0..1)
    let boundingBox: CGRect
    let confidence: Float
}

enum OCRContentLayout: String, Sendable, Equatable {
    case prose
    case multiColumn
    case table
    case diagramOrChart
}

enum OCRConfidenceLevel: String, Sendable, Equatable {
    case high = "High"
    case medium = "Medium"
    case low = "Low"
}

struct OCRResult: Sendable {
    let rawText: String
    let blocks: [OCRTextBlock]
    let detectedQRURLs: [URL]
    let engineName: String
    let averageConfidence: Float
    let hasLowConfidenceBlocks: Bool
    let confidenceLevel: OCRConfidenceLevel
    let usedHighAccuracyRetry: Bool

    init(
        rawText: String,
        blocks: [OCRTextBlock],
        detectedQRURLs: [URL],
        engineName: String,
        averageConfidence: Float? = nil,
        hasLowConfidenceBlocks: Bool? = nil,
        usedHighAccuracyRetry: Bool = false
    ) {
        self.rawText = rawText
        self.blocks = blocks
        self.detectedQRURLs = detectedQRURLs
        self.engineName = engineName
        let avg: Float
        if let averageConfidence {
            avg = averageConfidence
        } else if blocks.isEmpty {
            avg = 0
        } else {
            avg = blocks.reduce(Float(0)) { $0 + $1.confidence } / Float(blocks.count)
        }
        self.averageConfidence = avg

        let hasLow = hasLowConfidenceBlocks ?? blocks.contains { $0.confidence < 0.55 }
        self.hasLowConfidenceBlocks = hasLow

        if blocks.isEmpty || avg < 0.62 {
            self.confidenceLevel = .low
        } else if avg >= 0.82 && !hasLow {
            self.confidenceLevel = .high
        } else {
            self.confidenceLevel = .medium
        }

        self.usedHighAccuracyRetry = usedHighAccuracyRetry
    }
}

struct OCROptions: Sendable {
    let fastRecognition: Bool
    let automaticLanguageDetection: Bool
    let recognitionLanguages: [String]
    let customWords: [String]
    let detectQRCodes: Bool
}

enum OCREngineError: LocalizedError {
    case invalidImage
    case unsupportedLanguage(String)
    case tesseractNotInstalled
    case tesseractLanguagePackMissing(String)
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "The captured image could not be processed."
        case .unsupportedLanguage(let lang):
            return "Language '\(lang)' is not supported by the active OCR engine."
        case .tesseractNotInstalled:
            return "Tesseract CLI was not found. Install it (e.g. via Homebrew: brew install tesseract) or switch back to Apple Vision."
        case .tesseractLanguagePackMissing(let lang):
            return "Tesseract language pack '\(lang)' is not installed. Download it in Settings → Tesseract."
        case .recognitionFailed(let reason):
            return "OCR failed: \(reason)"
        }
    }
}

protocol OCREngine: Sendable {
    var name: String { get }
    func recognize(image: CGImage, options: OCROptions) async throws -> OCRResult
}
