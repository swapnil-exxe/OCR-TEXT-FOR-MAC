import CoreGraphics
import Foundation

struct OCRTextBlock: Sendable, Equatable {
    let text: String
    /// Normalized bounding box in Vision coordinates (origin bottom-left, 0..1)
    let boundingBox: CGRect
    let confidence: Float
}

struct OCRResult: Sendable {
    let rawText: String
    let blocks: [OCRTextBlock]
    let detectedQRURLs: [URL]
    let engineName: String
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
