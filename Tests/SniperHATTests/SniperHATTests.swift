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

    @Test("TextFormatter keeps multi-column prose separated")
    func textFormatterMultiColumnProse() {
        let blocks = [
            OCRTextBlock(text: "Left column first line", boundingBox: CGRect(x: 0.05, y: 0.80, width: 0.35, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Left column second line", boundingBox: CGRect(x: 0.05, y: 0.70, width: 0.35, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Right column first line", boundingBox: CGRect(x: 0.55, y: 0.80, width: 0.35, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Right column second line", boundingBox: CGRect(x: 0.55, y: 0.70, width: 0.35, height: 0.05), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "", blocks: blocks, detectedQRURLs: [], engineName: "Test")
        let formatted = TextFormatter.formatWithLayout(result: result, ignoreLineBreaks: false, tableMode: .automatic)
        #expect(formatted.layout == .multiColumn)
        #expect(formatted.text == "Left column first line\nLeft column second line\n\nRight column first line\nRight column second line")
    }

    @Test("TextFormatter preserves blank cells in tables and coffee index")
    func textFormatterTableBlankCellsAndCoffeeIndex() {
        let blocks = [
            OCRTextBlock(text: "Origin", boundingBox: CGRect(x: 0.05, y: 0.85, width: 0.12, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "Notes", boundingBox: CGRect(x: 0.38, y: 0.85, width: 0.12, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "Price/kg", boundingBox: CGRect(x: 0.72, y: 0.85, width: 0.14, height: 0.04), confidence: 0.99),
            // Row 2 has a blank middle cell ("Notes")
            OCRTextBlock(text: "Ethiopia", boundingBox: CGRect(x: 0.05, y: 0.75, width: 0.14, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "$6.40", boundingBox: CGRect(x: 0.72, y: 0.75, width: 0.10, height: 0.04), confidence: 0.99),
            // Row 3 has all three cells
            OCRTextBlock(text: "Colombia", boundingBox: CGRect(x: 0.05, y: 0.65, width: 0.15, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "Washed", boundingBox: CGRect(x: 0.38, y: 0.65, width: 0.12, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "$5.85", boundingBox: CGRect(x: 0.72, y: 0.65, width: 0.10, height: 0.04), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "", blocks: blocks, detectedQRURLs: [], engineName: "Test")
        let formatted = TextFormatter.formatWithLayout(result: result, ignoreLineBreaks: false, tableMode: .automatic)
        #expect(formatted.layout == .table)
        #expect(formatted.text == "Origin\tNotes\tPrice/kg\nEthiopia\t\t$6.40\nColombia\tWashed\t$5.85")
    }

    @Test("TextFormatter preserves bullet lists when ignoring line breaks")
    func textFormatterBulletListPreservation() {
        let blocks = [
            OCRTextBlock(text: "Shopping list:", boundingBox: CGRect(x: 0.1, y: 0.85, width: 0.25, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "- Espresso beans", boundingBox: CGRect(x: 0.1, y: 0.78, width: 0.28, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "- Oat milk", boundingBox: CGRect(x: 0.1, y: 0.71, width: 0.20, height: 0.05), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "", blocks: blocks, detectedQRURLs: [], engineName: "Test")
        let formatted = TextFormatter.format(result: result, ignoreLineBreaks: true, tableMode: .plainText)
        #expect(formatted == "Shopping list:\n- Espresso beans\n- Oat milk")
    }

    @Test("TextFormatter detects scattered diagram labels")
    func textFormatterDiagramDetection() {
        let blocks = [
            OCRTextBlock(text: "System Diagram", boundingBox: CGRect(x: 0.35, y: 0.90, width: 0.30, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "1. Input", boundingBox: CGRect(x: 0.08, y: 0.65, width: 0.15, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "2. OCR", boundingBox: CGRect(x: 0.44, y: 0.50, width: 0.12, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "3. Output", boundingBox: CGRect(x: 0.78, y: 0.30, width: 0.15, height: 0.04), confidence: 0.99),
            OCRTextBlock(text: "Legend", boundingBox: CGRect(x: 0.22, y: 0.12, width: 0.12, height: 0.04), confidence: 0.99)
        ]
        let result = OCRResult(rawText: "", blocks: blocks, detectedQRURLs: [], engineName: "Test")
        let formatted = TextFormatter.formatWithLayout(result: result, ignoreLineBreaks: false, tableMode: .automatic)
        #expect(formatted.layout == .diagramOrChart)
        #expect(formatted.text.contains("System Diagram"))
        #expect(formatted.text.contains("1. Input"))
        #expect(formatted.text.contains("3. Output"))
    }

    @Test("VisionOCREngine preserves brackets, punctuation, and small text")
    func visionOCRBracketsAndSmallText() async throws {
        let size = NSSize(width: 720, height: 180)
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
            .font: NSFont.monospacedSystemFont(ofSize: 20, weight: .medium),
            .foregroundColor: NSColor.black
        ]
        ("[2026] (Coffee Index: $4.25/kg)" as NSString).draw(at: NSPoint(x: 32, y: 76), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()

        let engine = VisionOCREngine()
        let options = OCROptions(
            fastRecognition: true,
            automaticLanguageDetection: true,
            recognitionLanguages: ["en-US"],
            customWords: [],
            detectQRCodes: false
        )
        let result = try await engine.recognize(image: try #require(rep.cgImage), options: options)
        #expect(result.rawText.contains("[2026]"))
        #expect(result.rawText.contains("$4.25/kg"))
    }

    @Test("OCRResult classifies High, Medium, and Low confidence accurately")
    func ocrConfidenceLevelClassification() {
        let high = OCRResult(
            rawText: "Clear",
            blocks: [OCRTextBlock(text: "Clear", boundingBox: .zero, confidence: 0.96)],
            detectedQRURLs: [],
            engineName: "Test"
        )
        #expect(high.confidenceLevel == .high)

        let medium = OCRResult(
            rawText: "Okay",
            blocks: [OCRTextBlock(text: "Okay", boundingBox: .zero, confidence: 0.74)],
            detectedQRURLs: [],
            engineName: "Test"
        )
        #expect(medium.confidenceLevel == .medium)

        let low = OCRResult(
            rawText: "Unclear",
            blocks: [OCRTextBlock(text: "Unclear", boundingBox: .zero, confidence: 0.42)],
            detectedQRURLs: [],
            engineName: "Test"
        )
        #expect(low.confidenceLevel == .low)
    }

    @Test("VisionOCREngine recovers faint and mildly blurry text")
    func visionOCRFaintAndBlurryText() async throws {
        let size = NSSize(width: 640, height: 140)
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
        NSColor(white: 0.94, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 30, weight: .regular),
            .foregroundColor: NSColor(white: 0.65, alpha: 1)
        ]
        ("Faint Sample 123" as NSString).draw(at: NSPoint(x: 36, y: 52), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()

        let ci = CIImage(cgImage: try #require(rep.cgImage))
        let blurred = ci.applyingGaussianBlur(sigma: 1.1).cropped(to: ci.extent)
        let ctx = CIContext()
        let cg = try #require(ctx.createCGImage(blurred, from: blurred.extent))

        let engine = VisionOCREngine()
        let options = OCROptions(
            fastRecognition: true,
            automaticLanguageDetection: false,
            recognitionLanguages: ["en-US"],
            customWords: [],
            detectQRCodes: false
        )
        let result = try await engine.recognize(image: cg, options: options)
        #expect(result.rawText.localizedCaseInsensitiveContains("Faint"))
        #expect(result.rawText.contains("123"))
    }

    @Test("60-line benchmark preserves line count, numbering, mixed case, and repeated lines")
    func sixtyLineBenchmarkPreservation() async throws {
        let width = 2400
        let height = 1800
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
            .font: NSFont.monospacedSystemFont(ofSize: 18, weight: .regular),
            .foregroundColor: NSColor.black
        ]
        let sampleLine = "SniperHAT performance benchmark line with numbers 1234567890 and mixedCaseText."
        for i in 0..<60 {
            let y = CGFloat(height) - 30 - CGFloat(i) * 26
            ("\(i + 1). \(sampleLine)" as NSString).draw(at: NSPoint(x: 24, y: y), withAttributes: attrs)
        }
        NSGraphicsContext.restoreGraphicsState()

        let cg = try #require(rep.cgImage)
        let engine = VisionOCREngine()
        let options = OCROptions(
            fastRecognition: true,
            automaticLanguageDetection: false,
            recognitionLanguages: ["en-US"],
            customWords: ["SniperHAT", "mixedCaseText"],
            detectQRCodes: false
        )
        let ocrResult = try await engine.recognize(image: cg, options: options)
        let formatted = TextFormatter.format(result: ocrResult, ignoreLineBreaks: false, tableMode: .automatic)
        let lines = formatted.components(separatedBy: "\n").filter { !$0.isEmpty }
        print("[60-LINE] count=\(lines.count) chars=\(formatted.count) first=\(lines.first ?? "nil") last=\(lines.last ?? "nil")")

        #expect(lines.count == 60)
        #expect(lines.first?.contains("SniperHAT") == true)
        #expect(lines.first?.contains("mixedCaseText.") == true)
        #expect(lines.last?.contains("SniperHAT performance benchmark line with numbers 1234567890 and mixedCaseText.") == true)
        #expect(lines.filter { $0.contains("123456789") }.count == 60)
    }

    @Test("TesseractOCREngine recognizes text via stdin TSV without disk writes")
    func tesseractOCRLocalTest() async throws {
        guard let binary = await TesseractManager.shared.tesseractBinaryPath else {
            return
        }
        let size = NSSize(width: 620, height: 120)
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
            .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .regular),
            .foregroundColor: NSColor.black
        ]
        ("[2026] Tesseract Local OCR" as NSString).draw(at: NSPoint(x: 24, y: 44), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()

        let tessDir = await TesseractManager.shared.tessdataDirectory.path
        let engine = TesseractOCREngine(binaryPath: binary, tessdataPath: tessDir, languageCode: "eng")
        let options = OCROptions(
            fastRecognition: false,
            automaticLanguageDetection: false,
            recognitionLanguages: ["en-US"],
            customWords: [],
            detectQRCodes: false
        )
        let result = try await engine.recognize(image: try #require(rep.cgImage), options: options)
        #expect(result.rawText.contains("Tesseract"))
        #expect(result.rawText.contains("[2026]"))
        #expect(!result.blocks.isEmpty)
    }
}
