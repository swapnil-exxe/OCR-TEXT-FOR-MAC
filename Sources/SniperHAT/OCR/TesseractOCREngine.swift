import AppKit
import Combine
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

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
        var codes = Set<String>()
        let dirs = [
            tessdataDirectory.path,
            "/opt/homebrew/share/tessdata",
            "/usr/local/share/tessdata"
        ]
        for dir in dirs {
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            for file in contents where file.hasSuffix(".traineddata") {
                codes.insert(String(file.dropLast(".traineddata".count)))
            }
        }
        installedCodes = codes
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
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
    private let binaryPath: String
    private let tessdataPath: String
    private let languageCode: String

    init(binaryPath: String, tessdataPath: String, languageCode: String) {
        self.binaryPath = binaryPath
        self.tessdataPath = tessdataPath
        self.languageCode = languageCode
    }

    func recognize(image: CGImage, options: OCROptions) async throws -> OCRResult {
        guard image.width >= 4 && image.height >= 4 else {
            throw OCREngineError.invalidImage
        }

        let resolvedTessdataDir = Self.resolveTessdataDir(preferred: tessdataPath, languageCode: languageCode)
        guard let resolvedTessdataDir else {
            throw OCREngineError.tesseractLanguagePackMissing(languageCode)
        }

        return try await Task.detached(priority: .userInitiated) {
            var blocks = try Self.runTesseractTSV(
                image: image,
                binaryPath: self.binaryPath,
                tessdataDir: resolvedTessdataDir,
                languageCode: self.languageCode,
                psm: "6"
            )

            // Fallback 1: Inverted high-contrast grayscale (white/light text on dark wallpapers)
            if blocks.isEmpty, let inverted = Self.makeEnhancedImage(image, invertColors: true, upscale: true) {
                if let invBlocks = try? Self.runTesseractTSV(
                    image: inverted,
                    binaryPath: self.binaryPath,
                    tessdataDir: resolvedTessdataDir,
                    languageCode: self.languageCode,
                    psm: "6"
                ), !invBlocks.isEmpty {
                    blocks = invBlocks
                }
            }

            // Fallback 2: High-contrast upscaled grayscale + sparse text mode (psm 11) for scattered diagrams/wallpapers
            if blocks.isEmpty, let enhanced = Self.makeEnhancedImage(image, invertColors: false, upscale: true) {
                if let sparseBlocks = try? Self.runTesseractTSV(
                    image: enhanced,
                    binaryPath: self.binaryPath,
                    tessdataDir: resolvedTessdataDir,
                    languageCode: self.languageCode,
                    psm: "11"
                ), !sparseBlocks.isEmpty {
                    blocks = sparseBlocks
                }
            }

            var qrURLs: [URL] = []
            if options.detectQRCodes {
                let barcodeReq = VNDetectBarcodesRequest()
                barcodeReq.symbologies = [.qr]
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                if (try? handler.perform([barcodeReq])) != nil, let results = barcodeReq.results {
                    for qr in results {
                        if let payload = qr.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                           let url = URL(string: payload),
                           let scheme = url.scheme?.lowercased(),
                           ["http", "https"].contains(scheme) {
                            qrURLs.append(url)
                        }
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

    private static func resolveTessdataDir(preferred: String, languageCode: String) -> String? {
        let candidates = [
            preferred,
            "/opt/homebrew/share/tessdata",
            "/usr/local/share/tessdata"
        ]
        for dir in candidates {
            let pack = (dir as NSString).appendingPathComponent("\(languageCode).traineddata")
            if FileManager.default.fileExists(atPath: pack) {
                return dir
            }
        }
        return nil
    }

    private static func runTesseractTSV(
        image: CGImage,
        binaryPath: String,
        tessdataDir: String,
        languageCode: String,
        psm: String
    ) throws -> [OCRTextBlock] {
        let pngData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(pngData, UTType.png.identifier as CFString, 1, nil) else {
            throw OCREngineError.invalidImage
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw OCREngineError.invalidImage
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = [
            "stdin",
            "stdout",
            "--tessdata-dir", tessdataDir,
            "-l", languageCode,
            "--oem", "1",
            "--psm", psm,
            "--loglevel", "OFF",
            "tsv"
        ]

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        stdinPipe.fileHandleForWriting.write(pngData as Data)
        try? stdinPipe.fileHandleForWriting.close()

        let outputData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errMsg = String(data: errData, encoding: .utf8) ?? "Unknown error"
            throw OCREngineError.recognitionFailed(errMsg.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        guard let tsv = String(data: outputData, encoding: .utf8) else { return [] }
        return parseTSV(tsv, imageWidth: CGFloat(image.width), imageHeight: CGFloat(image.height))
    }

    private static func parseTSV(_ tsv: String, imageWidth: CGFloat, imageHeight: CGFloat) -> [OCRTextBlock] {
        guard imageWidth > 0, imageHeight > 0 else { return [] }
        let lines = tsv.components(separatedBy: .newlines)
        guard lines.count > 1 else { return [] }

        var wordsByLine: [(lineKey: String, block: OCRTextBlock)] = []
        wordsByLine.reserveCapacity(lines.count)

        for row in lines.dropFirst() {
            guard !row.isEmpty else { continue }
            let cols = row.components(separatedBy: "\t")
            guard cols.count >= 12 else { continue }
            guard let level = Int(cols[0]), level == 5 else { continue }

            let word = cols[11].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty else { continue }

            guard let left = Double(cols[6]),
                  let top = Double(cols[7]),
                  let width = Double(cols[8]),
                  let height = Double(cols[9]) else {
                continue
            }

            let rawConf = Float(cols[10]) ?? 80.0
            let confidence = max(0, min(1, rawConf / 100.0))

            // Convert top-left pixel coordinates to Vision normalized bottom-left coordinates (0..1)
            let normX = CGFloat(left) / imageWidth
            let normW = CGFloat(width) / imageWidth
            let normH = CGFloat(height) / imageHeight
            let normY = 1.0 - (CGFloat(top + height) / imageHeight)

            let lineKey = "\(cols[1])_\(cols[2])_\(cols[3])_\(cols[4])"
            let block = OCRTextBlock(
                text: word,
                boundingBox: CGRect(x: normX, y: normY, width: normW, height: normH),
                confidence: confidence
            )
            wordsByLine.append((lineKey: lineKey, block: block))
        }

        // Merge adjacent words on the same Tesseract line unless separated by a column-sized gap
        var merged: [(lineKey: String, block: OCRTextBlock)] = []
        merged.reserveCapacity(wordsByLine.count)
        for entry in wordsByLine {
            if let last = merged.last, last.lineKey == entry.lineKey {
                let gap = entry.block.boundingBox.minX - last.block.boundingBox.maxX
                let lineH = max(last.block.boundingBox.height, entry.block.boundingBox.height)
                if gap <= max(lineH * 1.8, 0.022) {
                    let combinedRect = last.block.boundingBox.union(entry.block.boundingBox)
                    let avgConf = (last.block.confidence + entry.block.confidence) * 0.5
                    merged[merged.count - 1] = (
                        lineKey: entry.lineKey,
                        block: OCRTextBlock(
                            text: last.block.text + " " + entry.block.text,
                            boundingBox: combinedRect,
                            confidence: avgConf
                        )
                    )
                    continue
                }
            }
            merged.append(entry)
        }
        return merged.map(\.block)
    }

    private static func makeEnhancedImage(_ image: CGImage, invertColors: Bool, upscale: Bool) -> CGImage? {
        var current = CIImage(cgImage: image)

        if upscale && image.width < 1400 && image.height < 900 {
            if let scaleFilter = CIFilter(name: "CILanczosScaleTransform") {
                scaleFilter.setValue(current, forKey: kCIInputImageKey)
                scaleFilter.setValue(2.0, forKey: kCIInputScaleKey)
                scaleFilter.setValue(1.0, forKey: kCIInputAspectRatioKey)
                if let out = scaleFilter.outputImage { current = out }
            }
        }

        if let colorFilter = CIFilter(name: "CIColorControls") {
            colorFilter.setValue(current, forKey: kCIInputImageKey)
            colorFilter.setValue(0.0, forKey: kCIInputSaturationKey)
            colorFilter.setValue(2.2, forKey: kCIInputContrastKey)
            if let out = colorFilter.outputImage { current = out }
        }

        if invertColors, let invertFilter = CIFilter(name: "CIColorInvert") {
            invertFilter.setValue(current, forKey: kCIInputImageKey)
            if let out = invertFilter.outputImage { current = out }
        }

        return sharedCIContext.createCGImage(current, from: current.extent.integral)
    }
}
