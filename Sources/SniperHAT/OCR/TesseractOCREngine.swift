import AppKit
import Combine
import CoreGraphics
import Foundation

struct TesseractLanguagePack: Identifiable, Hashable, Sendable {
    let code: String
    let name: String

    var id: String { code }
    var fileName: String { "\(code).traineddata" }
}

enum TesseractLanguageCatalog {
    static let all: [TesseractLanguagePack] = [
        .init(code: "eng", name: "English"),
        .init(code: "hin", name: "Hindi"),
        .init(code: "spa", name: "Spanish"),
        .init(code: "fra", name: "French"),
        .init(code: "deu", name: "German"),
        .init(code: "ita", name: "Italian"),
        .init(code: "por", name: "Portuguese"),
        .init(code: "rus", name: "Russian"),
        .init(code: "jpn", name: "Japanese"),
        .init(code: "kor", name: "Korean"),
        .init(code: "chi_sim", name: "Chinese (Simplified)"),
        .init(code: "chi_tra", name: "Chinese (Traditional)"),
        .init(code: "ara", name: "Arabic"),
        .init(code: "ben", name: "Bengali"),
        .init(code: "tam", name: "Tamil"),
        .init(code: "tel", name: "Telugu"),
        .init(code: "mar", name: "Marathi"),
        .init(code: "guj", name: "Gujarati"),
        .init(code: "pan", name: "Punjabi"),
        .init(code: "urd", name: "Urdu"),
        .init(code: "nld", name: "Dutch"),
        .init(code: "pol", name: "Polish"),
        .init(code: "tur", name: "Turkish"),
        .init(code: "vie", name: "Vietnamese"),
        .init(code: "tha", name: "Thai"),
        .init(code: "ukr", name: "Ukrainian"),
        .init(code: "heb", name: "Hebrew"),
        .init(code: "ell", name: "Greek"),
        .init(code: "swe", name: "Swedish"),
        .init(code: "nor", name: "Norwegian"),
        .init(code: "dan", name: "Danish"),
        .init(code: "fin", name: "Finnish"),
        .init(code: "ces", name: "Czech"),
        .init(code: "ron", name: "Romanian"),
        .init(code: "hun", name: "Hungarian"),
        .init(code: "ind", name: "Indonesian"),
        .init(code: "msa", name: "Malay")
    ]
}

@MainActor
final class TesseractManager: ObservableObject {
    static let shared = TesseractManager()

    @Published var installedCodes: Set<String> = []
    @Published var downloadingCode: String?
    @Published var downloadProgress: Double = 0
    @Published var lastError: String?

    let tessdataDirectory: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.tessdataDirectory = appSupport.appendingPathComponent("SniperHAT/tessdata", isDirectory: true)
        try? FileManager.default.createDirectory(at: tessdataDirectory, withIntermediateDirectories: true)
        refreshInstalled()
    }

    var tesseractBinaryPath: String? {
        let candidates = [
            "/opt/homebrew/bin/tesseract",
            "/usr/local/bin/tesseract",
            "/usr/bin/tesseract"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    var isTesseractInstalled: Bool {
        tesseractBinaryPath != nil
    }

    func refreshInstalled() {
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: tessdataDirectory.path)) ?? []
        let codes = contents
            .filter { $0.hasSuffix(".traineddata") }
            .map { String($0.dropLast(".traineddata".count)) }
        installedCodes = Set(codes)
    }

    func downloadPack(_ pack: TesseractLanguagePack) async {
        guard downloadingCode == nil else { return }
        lastError = nil
        downloadingCode = pack.code
        downloadProgress = 0.05

        let urlString = "https://github.com/tesseract-ocr/tessdata_fast/raw/main/\(pack.fileName)"
        guard let url = URL(string: urlString) else {
            lastError = "Invalid language pack URL."
            downloadingCode = nil
            return
        }

        do {
            let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let expectedLength = http.expectedContentLength
            var data = Data()
            if expectedLength > 0 {
                data.reserveCapacity(Int(expectedLength))
            }
            var received: Int64 = 0
            for try await byte in asyncBytes {
                data.append(byte)
                received += 1
                if expectedLength > 0, received % 32768 == 0 {
                    downloadProgress = min(0.98, Double(received) / Double(expectedLength))
                }
            }
            let destination = tessdataDirectory.appendingPathComponent(pack.fileName)
            try data.write(to: destination, options: .atomic)
            downloadProgress = 1.0
            refreshInstalled()
        } catch {
            lastError = "Failed to download \(pack.name): \(error.localizedDescription)"
        }
        downloadingCode = nil
    }

    func removePack(_ pack: TesseractLanguagePack) {
        let fileURL = tessdataDirectory.appendingPathComponent(pack.fileName)
        try? FileManager.default.removeItem(at: fileURL)
        refreshInstalled()
    }
}

final class TesseractOCREngine: OCREngine, @unchecked Sendable {
    let name = "Tesseract (Local)"
    private let binaryPath: String
    private let tessdataPath: String
    private let languageCode: String

    init(binaryPath: String, tessdataPath: String, languageCode: String) {
        self.binaryPath = binaryPath
        self.tessdataPath = tessdataPath
        self.languageCode = languageCode
    }

    func recognize(image: CGImage, options: OCROptions) async throws -> OCRResult {
        let packPath = (tessdataPath as NSString).appendingPathComponent("\(languageCode).traineddata")
        guard FileManager.default.fileExists(atPath: packPath) else {
            throw OCREngineError.tesseractLanguagePackMissing(languageCode)
        }

        return try await Task.detached(priority: .userInitiated) {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("sniperhat_\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: tempURL) }

            let rep = NSBitmapImageRep(cgImage: image)
            guard let pngData = rep.representation(using: .png, properties: [:]) else {
                throw OCREngineError.invalidImage
            }
            try pngData.write(to: tempURL, options: .atomic)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: self.binaryPath)
            process.arguments = [
                tempURL.path,
                "stdout",
                "--tessdata-dir", self.tessdataPath,
                "-l", self.languageCode,
                "--psm", "6"
            ]

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            try process.run()
            process.waitUntilExit()

            let outputData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()

            guard process.terminationStatus == 0 else {
                let errMsg = String(data: errData, encoding: .utf8) ?? "Unknown error"
                throw OCREngineError.recognitionFailed(errMsg.trimmingCharacters(in: .whitespacesAndNewlines))
            }

            let text = (String(data: outputData, encoding: .utf8) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            return OCRResult(
                rawText: text,
                blocks: [],
                detectedQRURLs: [],
                engineName: self.name
            )
        }.value
    }
}
