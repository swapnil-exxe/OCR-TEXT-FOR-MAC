import AppKit
import CoreGraphics
import Testing
@testable import SniperHAT

@Suite("SniperHAT Performance Benchmarks")
struct PerformanceBenchmarkTests {
    private static func makeTextImage(lines: Int, width: Int, height: Int, fontSize: CGFloat = 18) throws -> CGImage {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: NSColor.black
        ]
        let sampleLine = "SniperHAT performance benchmark line with numbers 1234567890 and mixedCaseText."
        let lineHeight = fontSize + 8
        for i in 0..<lines {
            let y = CGFloat(height) - 30 - CGFloat(i) * lineHeight
            if y < 10 { break }
            ("\(i + 1). \(sampleLine)" as NSString).draw(at: NSPoint(x: 24, y: y), withAttributes: attrs)
        }
        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.cgImage)
    }

    @Test("Benchmark Short, Medium, and Large OCR + Format + Clipboard")
    func benchmarkOCRPipeline() async throws {
        let cases: [(label: String, lines: Int, w: Int, h: Int)] = [
            ("Short (1 line, 800x100)", 1, 800, 100),
            ("Medium (15 lines, 1400x520)", 15, 1400, 520),
            ("Large (60 lines, 2400x1800)", 60, 2400, 1800)
        ]

        let engine = VisionOCREngine()
        for mode in [("Accurate", false, true), ("Fast", true, false)] {
            let options = OCROptions(
                fastRecognition: mode.1,
                automaticLanguageDetection: mode.2,
                recognitionLanguages: ["en-US"],
                customWords: [],
                detectQRCodes: false
            )

            for item in cases {
                let image = try Self.makeTextImage(lines: item.lines, width: item.w, height: item.h)

                let tOcr0 = CFAbsoluteTimeGetCurrent()
                let ocrResult = try await engine.recognize(image: image, options: options)
                let ocrMs = (CFAbsoluteTimeGetCurrent() - tOcr0) * 1000

                let tFmt0 = CFAbsoluteTimeGetCurrent()
                let formatted = TextFormatter.format(
                    result: ocrResult,
                    ignoreLineBreaks: false,
                    tableMode: .automatic
                )
                let fmtMs = (CFAbsoluteTimeGetCurrent() - tFmt0) * 1000

                let tClip0 = CFAbsoluteTimeGetCurrent()
                await MainActor.run {
                    ClipboardService.shared.copyText(formatted)
                }
                let clipMs = (CFAbsoluteTimeGetCurrent() - tClip0) * 1000

                let totalMs = ocrMs + fmtMs + clipMs
                print(String(format: "[BENCH][%@] %@ | blocks=%d chars=%d | OCR=%.1fms Format=%.2fms Clip=%.2fms Total=%.1fms",
                             mode.0, item.label, ocrResult.blocks.count, formatted.count, ocrMs, fmtMs, clipMs, totalMs))
                #expect(!formatted.isEmpty)
            }
        }
    }
}
