import AppKit
import Combine
import CoreGraphics
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    let settings = AppSettings.shared
    lazy var permissions = PermissionService.shared
    lazy var history = HistoryService.shared
    lazy var watchMode = WatchModeService.shared
    let shortcuts = ShortcutService.shared

    private lazy var overlayController = SelectionOverlayController()
    private lazy var captureService = ScreenCaptureService()
    private lazy var visionEngine = VisionOCREngine()

    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?
    private var permissionWindow: NSWindow?
    private let animatedWindowDelegate = AnimatedWindowDelegate()
    private var isCapturing = false
    private var hasShownPermissionGuideWhileDenied = false
    private var permissionCancellable: AnyCancellable?

    private init() {}

    func bootstrap() {
        shortcuts.start { [weak self] action in
            self?.handleShortcut(action)
        }
        permissionCancellable = permissions.$hasScreenRecordingPermission
            .receive(on: RunLoop.main)
            .sink { [weak self] granted in
                guard let self, granted else { return }
                self.hasShownPermissionGuideWhileDenied = false
                if let win = self.permissionWindow, win.isVisible {
                    win.performClose(nil)
                }
            }
        if let (_, firstError) = shortcuts.registrationErrors.first {
            HUDToastController.shared.show(
                title: "Shortcut Conflict",
                subtitle: firstError,
                style: .warning,
                duration: 4.0
            )
        }
    }

    func handleShortcut(_ action: ShortcutAction) {
        switch action {
        case .captureScreenToClipboard:
            startScreenCapture(multiRegion: false, runAutomation: false)
        case .captureClipboardToClipboard:
            captureFromClipboard(runAutomation: false)
        case .multiRegionToClipboard:
            startScreenCapture(multiRegion: true, runAutomation: false)
        case .multiRegionToAutomation:
            startScreenCapture(multiRegion: true, runAutomation: true)
        case .captureScreenToAutomation:
            startScreenCapture(multiRegion: false, runAutomation: true)
        case .captureClipboardToAutomation:
            captureFromClipboard(runAutomation: true)
        }
    }

    func handleQuickAction() {
        switch settings.quickAction {
        case .none:
            break
        case .captureScreen:
            startScreenCapture(multiRegion: false, runAutomation: false)
        case .captureMultiRegion:
            startScreenCapture(multiRegion: true, runAutomation: false)
        case .captureClipboard:
            captureFromClipboard(runAutomation: false)
        case .toggleWatchMode:
            toggleWatchMode()
        }
    }

    func startScreenCapture(multiRegion: Bool, runAutomation: Bool) {
        if isCapturing {
            if !overlayController.isSelecting {
                HUDToastController.shared.show(
                    title: "Capture in Progress",
                    subtitle: "Finishing the previous capture…",
                    style: .info,
                    duration: 1.4
                )
            }
            return
        }

        guard permissions.refreshStatus() else {
            if hasShownPermissionGuideWhileDenied {
                HUDToastController.shared.show(
                    title: "Screen Recording Permission Off",
                    subtitle: "Enable SniperHAT in Screen & System Audio Recording.",
                    style: .warning,
                    duration: 3.5,
                    actionTitle: "Open Settings"
                ) { [weak self] in
                    self?.permissions.openScreenRecordingSettings()
                }
            } else {
                hasShownPermissionGuideWhileDenied = true
                showPermissionGuide()
            }
            return
        }

        hasShownPermissionGuideWhileDenied = false
        beginOverlaySelection(multiRegion: multiRegion, runAutomation: runAutomation)
    }

    private func beginOverlaySelection(multiRegion: Bool, runAutomation: Bool) {
        isCapturing = true
        overlayController.beginSelection(multiRegion: multiRegion) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .cancelled:
                self.isCapturing = false
            case .completed(let regions):
                Task { @MainActor in
                    await self.processSelectedRegions(regions, multiRegion: multiRegion, runAutomation: runAutomation)
                    self.isCapturing = false
                }
            }
        }
    }

    func captureFromClipboard(runAutomation: Bool) {
        switch ClipboardService.shared.inspectImage() {
        case .image(let cgImage, _):
            Task { @MainActor in
                await processSingleImage(
                    cgImage,
                    sourceLabel: "Clipboard",
                    runAutomation: runAutomation
                )
            }
        case .textOnly:
            SoundAndNotificationService.shared.playErrorSoundIfEnabled()
            HUDToastController.shared.show(
                title: "Clipboard Contains Text",
                subtitle: "Copy an image to run OCR. Your existing text was preserved.",
                style: .warning,
                duration: 2.8
            )
        case .emptyOrUnsupported:
            SoundAndNotificationService.shared.playErrorSoundIfEnabled()
            HUDToastController.shared.show(
                title: "No Image on Clipboard",
                subtitle: "Copy an image or screenshot first.",
                style: .info,
                duration: 2.4
            )
        }
    }

    func toggleWatchMode() {
        if watchMode.isActive {
            watchMode.stop()
            HUDToastController.shared.show(
                title: "Watch Mode Stopped",
                subtitle: "Clipboard monitoring is now off.",
                style: .info,
                duration: 1.8
            )
        } else {
            watchMode.start { [weak self] cgImage, _ in
                guard let self else { return }
                if self.settings.watchModeBehavior == .copyAutomatically {
                    Task { @MainActor in
                        await self.processSingleImage(cgImage, sourceLabel: "Watch Mode", runAutomation: false)
                    }
                } else {
                    HUDToastController.shared.show(
                        title: "Clipboard Image Detected",
                        subtitle: "Run OCR and copy text?",
                        style: .info,
                        duration: 6.0,
                        actionTitle: "Copy Text"
                    ) { [weak self] in
                        guard let self else { return }
                        Task { @MainActor in
                            await self.processSingleImage(cgImage, sourceLabel: "Watch Mode", runAutomation: false)
                        }
                    }
                }
            }
            HUDToastController.shared.show(
                title: "Watch Mode Active",
                subtitle: settings.watchModeBehavior == .copyAutomatically
                    ? "New clipboard images will be recognized automatically."
                    : "SniperHAT will ask before copying clipboard images.",
                style: .info,
                duration: 2.6
            )
        }
    }

    // MARK: - OCR Pipeline

    private func activeOCREngine() throws -> OCREngine {
        if settings.useTesseractEngine {
            guard let binary = TesseractManager.shared.tesseractBinaryPath else {
                throw OCREngineError.tesseractNotInstalled
            }
            return TesseractOCREngine(
                binaryPath: binary,
                tessdataPath: TesseractManager.shared.tessdataDirectory.path,
                languageCode: settings.selectedTesseractLanguage
            )
        }
        return visionEngine
    }

    private func makeOCROptions() -> OCROptions {
        OCROptions(
            fastRecognition: settings.fastRecognition,
            automaticLanguageDetection: settings.automaticLanguageDetection,
            recognitionLanguages: [settings.selectedVisionLanguage],
            customWords: settings.customWordsList,
            detectQRCodes: settings.openURLsFromQRCode
        )
    }

    private func processSelectedRegions(
        _ regions: [SelectedScreenRegion],
        multiRegion: Bool,
        runAutomation: Bool
    ) async {
        do {
            let engine = try activeOCREngine()
            let options = makeOCROptions()
            let ignoreLineBreaks = settings.ignoreLineBreaks
            let tableMode = settings.tableDetectionMode
            let captureSvc = self.captureService

            // Capture & OCR regions concurrently while preserving selection order and isolating failures
            struct RegionCaptureOutcome {
                let index: Int
                let text: String?
                let image: CGImage?
                let layout: OCRContentLayout
                let averageConfidence: Float
                let confidenceLevel: OCRConfidenceLevel
                let qrURLs: [URL]
                let error: Error?
            }

            var orderedResults: [RegionCaptureOutcome] = []
            orderedResults.reserveCapacity(regions.count)

            await withTaskGroup(of: RegionCaptureOutcome.self) { group in
                for (idx, region) in regions.enumerated() {
                    group.addTask {
                        do {
                            let image = try await captureSvc.captureRegion(region)
                            let result = try await engine.recognize(image: image, options: options)
                            let formattedResult = TextFormatter.formatWithLayout(
                                result: result,
                                ignoreLineBreaks: ignoreLineBreaks,
                                tableMode: tableMode
                            )
                            let cleanText = formattedResult.text.isEmpty ? nil : formattedResult.text
                            return RegionCaptureOutcome(
                                index: idx,
                                text: cleanText,
                                image: regions.count == 1 ? image : nil,
                                layout: formattedResult.layout,
                                averageConfidence: result.averageConfidence,
                                confidenceLevel: result.confidenceLevel,
                                qrURLs: result.detectedQRURLs,
                                error: nil
                            )
                        } catch {
                            return RegionCaptureOutcome(
                                index: idx,
                                text: nil,
                                image: nil,
                                layout: .prose,
                                averageConfidence: 0,
                                confidenceLevel: .low,
                                qrURLs: [],
                                error: error
                            )
                        }
                    }
                }
                for await item in group {
                    orderedResults.append(item)
                }
            }

            orderedResults.sort { $0.index < $1.index }

            // If all regions failed with permissionDenied, surface permission guide
            if let permErr = orderedResults.compactMap({ $0.error as? ScreenCaptureError }).first(where: {
                if case .permissionDenied = $0 { return true }
                return false
            }), orderedResults.allSatisfy({ $0.text == nil }) {
                throw permErr
            }

            let texts = orderedResults.compactMap(\.text)
            let allQRURLs = orderedResults.flatMap(\.qrURLs)
            let singleImage = orderedResults.count == 1 ? orderedResults[0].image : nil
            let primaryLayout: OCRContentLayout = orderedResults.count == 1 ? orderedResults[0].layout : .prose
            let minConfidence = orderedResults.compactMap { $0.text != nil ? $0.averageConfidence : nil }.min() ?? 1.0
            let overallLevel: OCRConfidenceLevel = {
                let levels = orderedResults.compactMap { $0.text != nil ? $0.confidenceLevel : nil }
                if levels.contains(.low) { return .low }
                if levels.contains(.medium) { return .medium }
                return .high
            }()

            let combined = texts.joined(separator: "\n\n")
            guard !combined.isEmpty else {
                if let firstErr = orderedResults.compactMap(\.error).first {
                    throw firstErr
                }
                SoundAndNotificationService.shared.playErrorSoundIfEnabled()
                HUDToastController.shared.show(
                    title: "No Text Found",
                    subtitle: "Try selecting a clearer or larger region.",
                    style: .warning,
                    duration: 3.0,
                    actionTitle: "Try Again"
                ) { [weak self] in
                    self?.startScreenCapture(multiRegion: multiRegion, runAutomation: runAutomation)
                }
                return
            }

            deliverRecognizedText(
                combined,
                qrURLs: allQRURLs,
                sourceLabel: multiRegion ? "Multi-Region" : "Screen",
                runAutomation: runAutomation,
                sourceImage: singleImage,
                layout: primaryLayout,
                averageConfidence: minConfidence,
                confidenceLevel: overallLevel
            )
        } catch let capErr as ScreenCaptureError {
            switch capErr {
            case .permissionDenied:
                permissions.refreshStatus()
                showPermissionGuide()
            case .invalidCapturedImage:
                SoundAndNotificationService.shared.playErrorSoundIfEnabled()
                HUDToastController.shared.show(
                    title: "Invalid or Tiny Region",
                    subtitle: capErr.localizedDescription,
                    style: .warning,
                    duration: 3.0,
                    actionTitle: "Try Again"
                ) { [weak self] in
                    self?.startScreenCapture(multiRegion: multiRegion, runAutomation: runAutomation)
                }
            case .displayNotFound, .captureFailed:
                captureService.invalidateDisplayCache()
                SoundAndNotificationService.shared.playErrorSoundIfEnabled()
                HUDToastController.shared.show(
                    title: "Capture Failed",
                    subtitle: capErr.localizedDescription,
                    style: .error,
                    duration: 3.5,
                    actionTitle: "Retry"
                ) { [weak self] in
                    self?.startScreenCapture(multiRegion: multiRegion, runAutomation: runAutomation)
                }
            }
        } catch {
            showErrorToast(error.localizedDescription)
        }
    }

    private func processSingleImage(
        _ image: CGImage,
        sourceLabel: String,
        runAutomation: Bool
    ) async {
        do {
            let engine = try activeOCREngine()
            let options = makeOCROptions()
            let ignoreLineBreaks = settings.ignoreLineBreaks
            let tableMode = settings.tableDetectionMode

            let result = try await engine.recognize(image: image, options: options)
            let formattedResult = await Task.detached(priority: .userInitiated) {
                TextFormatter.formatWithLayout(
                    result: result,
                    ignoreLineBreaks: ignoreLineBreaks,
                    tableMode: tableMode
                )
            }.value

            guard !formattedResult.text.isEmpty else {
                SoundAndNotificationService.shared.playErrorSoundIfEnabled()
                HUDToastController.shared.show(
                    title: "No Text Found",
                    subtitle: "No readable text was detected in the image.",
                    style: .warning,
                    duration: 2.4
                )
                return
            }

            deliverRecognizedText(
                formattedResult.text,
                qrURLs: result.detectedQRURLs,
                sourceLabel: sourceLabel,
                runAutomation: runAutomation,
                sourceImage: image,
                layout: formattedResult.layout,
                averageConfidence: result.averageConfidence,
                confidenceLevel: result.confidenceLevel
            )
        } catch {
            showErrorToast(error.localizedDescription)
        }
    }

    private func deliverRecognizedText(
        _ text: String,
        qrURLs: [URL],
        sourceLabel: String,
        runAutomation: Bool,
        sourceImage: CGImage? = nil,
        layout: OCRContentLayout = .prose,
        averageConfidence: Float = 1.0,
        confidenceLevel: OCRConfidenceLevel = .high
    ) {
        // Always copy recognized text to the clipboard immediately so Paste (Cmd+V) pastes text.
        // For diagrams/charts, offer Options in the HUD to also copy the diagram image or both.
        guard ClipboardService.shared.copyText(text) else {
            SoundAndNotificationService.shared.playErrorSoundIfEnabled()
            HUDToastController.shared.show(
                title: "Clipboard Copy Failed",
                subtitle: "Could not write recognized text to the macOS clipboard.",
                style: .error,
                duration: 3.5
            )
            return
        }

        let preview = text.count > 56
            ? String(text.prefix(56)).replacingOccurrences(of: "\n", with: " ") + "…"
            : text.replacingOccurrences(of: "\n", with: " ")

        let toastTitle: String
        let toastStyle: HUDStyle
        let actionLabel: String?
        let duration: TimeInterval

        if layout == .diagramOrChart {
            toastTitle = "Diagram text copied • \(confidenceLevel.rawValue)"
            toastStyle = confidenceLevel == .low ? .warning : .success
            actionLabel = sourceImage != nil ? "Options" : nil
            duration = 3.5
        } else {
            switch confidenceLevel {
            case .high:
                toastTitle = "Text copied • High Confidence"
                toastStyle = .success
                actionLabel = sourceImage != nil ? "Review" : nil
                duration = 2.4
            case .medium:
                toastTitle = "Text copied • Medium Confidence"
                toastStyle = .info
                actionLabel = sourceImage != nil ? "Review / Retry" : nil
                duration = 3.2
            case .low:
                toastTitle = "Text copied • Low Confidence (Uncertain)"
                toastStyle = .warning
                actionLabel = sourceImage != nil ? "Review / Retry" : nil
                duration = 4.2
            }
        }

        HUDToastController.shared.show(
            title: toastTitle,
            subtitle: preview,
            style: toastStyle,
            duration: duration,
            actionTitle: actionLabel
        ) { [weak self] in
            if let sourceImage {
                self?.openReviewWindow(
                    text: text,
                    image: sourceImage,
                    layout: layout,
                    averageConfidence: averageConfidence
                )
            }
        }

        // Run optional history, sound, notifications, and automation afterward without blocking
        let shouldRunAutomation = runAutomation || settings.openURLsInText || settings.openURLsFromQRCode
        Task { @MainActor in
            if settings.historyEnabled {
                history.record(text: text, sourceLabel: sourceLabel)
            }
            SoundAndNotificationService.shared.playSuccessSoundIfEnabled()
            SoundAndNotificationService.shared.sendSystemNotificationIfEnabled(recognizedText: text)

            if shouldRunAutomation {
                if let automationError = await AutomationService.shared.runPostCaptureAutomation(
                    text: text,
                    qrURLs: qrURLs,
                    explicitAutomationRequested: runAutomation,
                    settings: settings
                ) {
                    HUDToastController.shared.show(
                        title: "Automation Notice",
                        subtitle: automationError,
                        style: .warning,
                        duration: 3.5
                    )
                }
            }
        }
    }

    private func showErrorToast(_ message: String) {
        SoundAndNotificationService.shared.playErrorSoundIfEnabled()
        HUDToastController.shared.show(
            title: "Capture Error",
            subtitle: message,
            style: .error,
            duration: 3.5
        )
    }

    // MARK: - Windows

    func showSettings() {
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsWindowView())
            let win = NSWindow(contentViewController: hosting)
            win.title = "SniperHAT Settings"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.isReleasedWhenClosed = false
            win.delegate = animatedWindowDelegate
            win.center()
            settingsWindow = win
        }
        if let win = settingsWindow {
            AnimatedWindowDelegate.present(win)
        }
    }

    func showHistory() {
        if historyWindow == nil {
            let hosting = NSHostingController(rootView: HistoryWindowView())
            let win = NSWindow(contentViewController: hosting)
            win.title = "SniperHAT History"
            win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            win.isReleasedWhenClosed = false
            win.delegate = animatedWindowDelegate
            win.center()
            historyWindow = win
        }
        if let win = historyWindow {
            AnimatedWindowDelegate.present(win)
        }
    }

    func showPermissionGuide() {
        if permissionWindow == nil {
            let hosting = NSHostingController(rootView: PermissionGuideView { [weak self] in
                self?.permissionWindow?.performClose(nil)
            })
            let win = NSWindow(contentViewController: hosting)
            win.title = "Screen Recording Permission"
            win.styleMask = [.titled, .closable]
            win.isReleasedWhenClosed = false
            win.delegate = animatedWindowDelegate
            win.center()
            permissionWindow = win
        }
        if let win = permissionWindow {
            AnimatedWindowDelegate.present(win)
        }
    }

    private func openReviewWindow(
        text: String,
        image: CGImage,
        layout: OCRContentLayout,
        averageConfidence: Float
    ) {
        let engine = self.visionEngine
        let highAccOptions = OCROptions(
            fastRecognition: false,
            automaticLanguageDetection: true,
            recognitionLanguages: [settings.selectedVisionLanguage],
            customWords: settings.customWordsList,
            detectQRCodes: false
        )
        let ignoreLineBreaks = settings.ignoreLineBreaks
        let tableMode = settings.tableDetectionMode

        CaptureReviewController.shared.show(
            text: text,
            image: image,
            layout: layout,
            averageConfidence: averageConfidence
        ) { img in
            let result = try await engine.recognize(image: img, options: highAccOptions)
            return TextFormatter.format(
                result: result,
                ignoreLineBreaks: ignoreLineBreaks,
                tableMode: tableMode
            )
        }
    }
}
