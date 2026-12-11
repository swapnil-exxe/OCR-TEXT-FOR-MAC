import AppKit
import CoreGraphics
import Testing
@testable import SniperHAT

@Suite("SniperHAT Core Tests")
struct SniperHATTests {
    @Test("TextFormatter preserves and joins line breaks")
    func textFormatterProseAndLineBreaks() {
        let blocks = [
            OCRTextBlock(text: "Hello", boundingBox: CGRect(x: 0.1, y: 0.8, width: 0.2, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "world", boundingBox: CGRect(x: 0.1, y: 0.73, width: 0.2, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Next paragraph", boundingBox: CGRect(x: 0.1, y: 0.55, width: 0.3, height: 0.05), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "Hello\nworld\nNext paragraph", blocks: blocks, detectedQRURLs: [], engineName: "Test")

        let preserved = TextFormatter.format(result: result, ignoreLineBreaks: false, tableMode: .plainText)
        #expect(preserved == "Hello\nworld\nNext paragraph")

        let joined = TextFormatter.format(result: result, ignoreLineBreaks: true, tableMode: .plainText)
        #expect(joined == "Hello world\n\nNext paragraph")
    }

    @Test("TextFormatter automatic table detection")
    func textFormatterAutomaticTableDetection() {
        let blocks = [
            OCRTextBlock(text: "Item", boundingBox: CGRect(x: 0.1, y: 0.8, width: 0.1, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Price", boundingBox: CGRect(x: 0.5, y: 0.8, width: 0.1, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Apple", boundingBox: CGRect(x: 0.1, y: 0.7, width: 0.1, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "$2.00", boundingBox: CGRect(x: 0.5, y: 0.7, width: 0.1, height: 0.05), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "", blocks: blocks, detectedQRURLs: [], engineName: "Test")
        let formatted = TextFormatter.format(result: result, ignoreLineBreaks: false, tableMode: .automatic)
        #expect(formatted == "Item\tPrice\nApple\t$2.00")
    }

    @Test("VisionOCREngine recognizes rendered text locally")
    func visionOCRLocalRecognition() async throws {
        let size = NSSize(width: 600, height: 140)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width),
            pixelsHigh: Int(size.height),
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
        NSRect(origin: .zero, size: size).fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 36, weight: .semibold),
            .foregroundColor: NSColor.black
        ]
        ("SniperHAT Local OCR" as NSString).draw(at: NSPoint(x: 40, y: 48), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()

        let cgImage = try #require(rep.cgImage)
        let engine = VisionOCREngine()
        let options = OCROptions(
            fastRecognition: true,
            automaticLanguageDetection: true,
            recognitionLanguages: ["en-US"],
            customWords: ["SniperHAT"],
            detectQRCodes: false
        )
        let ocrResult = try await engine.recognize(image: cgImage, options: options)
        #expect(ocrResult.rawText.contains("SniperHAT"))
    }

    @MainActor
    @Test("AutomationService URL scheme builder")
    func automationURLSchemeBuilder() {
        #expect(AutomationService.validateURLSchemeTemplate("myapp://open") != nil)
        #expect(AutomationService.validateURLSchemeTemplate("myapp://open?q={text}") == nil)

        let url = AutomationService.buildURL(
            from: "myapp://open?q={text}",
            text: "hello world & more",
            appendNewLine: true
        )
        #expect(url?.absoluteString == "myapp://open?q=hello%20world%20%26%20more%0A")
    }

    @MainActor
    @Test("ShortcutService conflict detection")
    func shortcutConflictDetection() {
        let combo = KeyCombo(keyCode: 1, modifiers: 4096 | 512)
        let existing: [ShortcutAction: KeyCombo] = [.captureScreenToClipboard: combo]
        let conflict = ShortcutService.conflictDescription(
            for: combo,
            excluding: .captureClipboardToClipboard,
            in: existing
        )
        #expect(conflict != nil)

        let cmdQ = KeyCombo(keyCode: 12, modifiers: 256)
        #expect(ShortcutService.isCommonSystemShortcut(cmdQ))
    }

    @Test("VisionOCREngine falls back for dark wallpaper and non-English text in fast mode")
    func visionOCRFallbackForWallpaperAndMultilingual() async throws {
        // 1. Dark gradient wallpaper with subtle light-gray text
        let wallSize = NSSize(width: 640, height: 180)
        let wallRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(wallSize.width),
            pixelsHigh: Int(wallSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: wallRep)
        let gradient = NSGradient(colors: [
            NSColor(calibratedRed: 0.08, green: 0.12, blue: 0.25, alpha: 1),
            NSColor(calibratedRed: 0.18, green: 0.10, blue: 0.28, alpha: 1)
        ])!
        gradient.draw(in: NSRect(origin: .zero, size: wallSize), angle: 35)
        let wallAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 28, weight: .medium),
            .foregroundColor: NSColor(white: 0.72, alpha: 0.85)
        ]
        ("Wallpaper Text 2026" as NSString).draw(at: NSPoint(x: 40, y: 70), withAttributes: wallAttrs)
        NSGraphicsContext.restoreGraphicsState()

        let engine = VisionOCREngine()
        let fastOptions = OCROptions(
            fastRecognition: true,
            automaticLanguageDetection: true,
            recognitionLanguages: ["en-US"],
            customWords: [],
            detectQRCodes: false
        )
        let wallResult = try await engine.recognize(image: try #require(wallRep.cgImage), options: fastOptions)
        #expect(wallResult.rawText.localizedCaseInsensitiveContains("Wallpaper"))

        // 2. Non-English (Japanese) text while fast mode is enabled with en-US selected
        let jpSize = NSSize(width: 520, height: 140)
        let jpRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(jpSize.width),
            pixelsHigh: Int(jpSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: jpRep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: jpSize).fill()
        let jpAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 38, weight: .regular),
            .foregroundColor: NSColor.black
        ]
        ("東京テスト" as NSString).draw(at: NSPoint(x: 40, y: 46), withAttributes: jpAttrs)
        NSGraphicsContext.restoreGraphicsState()

        let jpResult = try await engine.recognize(image: try #require(jpRep.cgImage), options: fastOptions)
        #expect(!jpResult.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        // 3. Tightly cropped stylized serif/display name on a colorful wallpaper + Marathi text
        let nameSize = NSSize(width: 280, height: 64)
        let nameRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(nameSize.width),
            pixelsHigh: Int(nameSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: nameRep)
        let warmGrad = NSGradient(colors: [
            NSColor(calibratedRed: 0.72, green: 0.25, blue: 0.35, alpha: 1),
            NSColor(calibratedRed: 0.28, green: 0.18, blue: 0.55, alpha: 1)
        ])!
        warmGrad.draw(in: NSRect(origin: .zero, size: nameSize), angle: 20)
        let serifFont = NSFont(name: "Georgia-BoldItalic", size: 32) ?? NSFont.boldSystemFont(ofSize: 32)
        let nameAttrs: [NSAttributedString.Key: Any] = [
            .font: serifFont,
            .foregroundColor: NSColor(white: 0.92, alpha: 0.78)
        ]
        ("SWAPNIL" as NSString).draw(at: NSPoint(x: 16, y: 12), withAttributes: nameAttrs)
        NSGraphicsContext.restoreGraphicsState()

        let nameResult = try await engine.recognize(image: try #require(nameRep.cgImage), options: fastOptions)
        #expect(nameResult.rawText.localizedCaseInsensitiveContains("SWAPNIL"))
    }

    @Test("TextFormatter keeps centered stacked lines in exact top-to-bottom order")
    func textFormatterStackedCenteredLines() {
        let blocks = [
            OCRTextBlock(text: "THIRD", boundingBox: CGRect(x: 0.35, y: 0.08, width: 0.30, height: 0.25), confidence: 0.99),
            OCRTextBlock(text: "SECOND LINE WIDER", boundingBox: CGRect(x: 0.10, y: 0.38, width: 0.80, height: 0.26), confidence: 0.99),
            OCRTextBlock(text: "FIRST", boundingBox: CGRect(x: 0.30, y: 0.68, width: 0.40, height: 0.25), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "", blocks: blocks, detectedQRURLs: [], engineName: "Test")
        let formatted = TextFormatter.format(result: result, ignoreLineBreaks: false, tableMode: .automatic)
        #expect(formatted == "FIRST\nSECOND LINE WIDER\nTHIRD")
    }
}
