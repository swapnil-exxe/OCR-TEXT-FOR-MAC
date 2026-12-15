import AppKit
import CoreGraphics
import Foundation
import os
import ScreenCaptureKit

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case displayNotFound
    case invalidCapturedImage
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is required to capture screen text."
        case .displayNotFound:
            return "The selected display changed or is unavailable. Please try again."
        case .invalidCapturedImage:
            return "The captured region is too small or unreadable. Select a slightly larger area."
        case .captureFailed(let reason):
            return "Screen capture failed: \(reason)"
        }
    }
}

final class ScreenCaptureService: @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.sniperhat.app", category: "ScreenCapture")
    private let lock = NSLock()
    private var cachedDisplays: [CGDirectDisplayID: SCDisplay] = [:]
    private var cachedSelfApp: SCRunningApplication?
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.invalidateDisplayCache()
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    func invalidateDisplayCache() {
        lock.lock()
        cachedDisplays.removeAll()
        lock.unlock()
    }

    private func cachedDisplay(for displayID: CGDirectDisplayID) -> (SCDisplay, SCRunningApplication?)? {
        lock.lock()
        defer { lock.unlock() }
        guard let display = cachedDisplays[displayID] else { return nil }
        return (display, cachedSelfApp)
    }

    private func updateCachedDisplays(_ map: [CGDirectDisplayID: SCDisplay], selfApp: SCRunningApplication?) {
        lock.lock()
        cachedDisplays = map
        if let selfApp {
            cachedSelfApp = selfApp
        }
        lock.unlock()
    }

    private func resolveDisplay(for displayID: CGDirectDisplayID, forceRefresh: Bool = false) async throws -> (SCDisplay, SCRunningApplication?) {
        if !forceRefresh, let hit = cachedDisplay(for: displayID) {
            return hit
        }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            if PermissionService.isPermissionDeniedError(error) {
                throw ScreenCaptureError.permissionDenied
            }
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }

        var map: [CGDirectDisplayID: SCDisplay] = [:]
        for d in content.displays {
            map[d.displayID] = d
        }
        let pid = ProcessInfo.processInfo.processIdentifier
        let selfApp = content.applications.first { $0.processID == pid }
        updateCachedDisplays(map, selfApp: selfApp)

        guard let display = map[displayID] else {
            throw ScreenCaptureError.displayNotFound
        }
        return (display, selfApp)
    }

    func captureRegion(_ region: SelectedScreenRegion) async throws -> CGImage {
        let (display, selfApp) = try await resolveDisplay(for: region.displayID)
        do {
            return try await capture(region: region, on: display, excludingApp: selfApp)
        } catch let err as ScreenCaptureError {
            throw err
        } catch {
            // Retry once with refreshed display cache in case display config changed
            let (refreshed, refreshedApp) = try await resolveDisplay(for: region.displayID, forceRefresh: true)
            return try await capture(region: region, on: refreshed, excludingApp: refreshedApp)
        }
    }

    private func capture(region: SelectedScreenRegion, on display: SCDisplay, excludingApp: SCRunningApplication?) async throws -> CGImage {
        let excludedApps = excludingApp.map { [$0] } ?? []
        let filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.sourceRect = region.displayLocalTopLeftRect
        config.width = max(1, Int(round(region.displayLocalTopLeftRect.width * region.scaleFactor)))
        config.height = max(1, Int(round(region.displayLocalTopLeftRect.height * region.scaleFactor)))
        config.scalesToFit = false
        config.showsCursor = false

        let startTime = CFAbsoluteTimeGetCurrent()
        do {
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            let elapsedMs = Int((CFAbsoluteTimeGetCurrent() - startTime) * 1000)
            Self.logger.debug("Captured region \(image.width)x\(image.height) display=\(region.displayID) scale=\(region.scaleFactor, format: .fixed(precision: 1)) durationMs=\(elapsedMs)")
            guard image.width >= 8, image.height >= 8 else {
                throw ScreenCaptureError.invalidCapturedImage
            }
            return image
        } catch let capErr as ScreenCaptureError {
            throw capErr
        } catch {
            if PermissionService.isPermissionDeniedError(error) {
                throw ScreenCaptureError.permissionDenied
            }
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }
    }
}
