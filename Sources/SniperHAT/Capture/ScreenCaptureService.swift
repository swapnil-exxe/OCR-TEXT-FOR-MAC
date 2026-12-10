import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case displayNotFound
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is required to capture screen text."
        case .displayNotFound:
            return "The selected display could not be found."
        case .captureFailed(let reason):
            return "Screen capture failed: \(reason)"
        }
    }
}

final class ScreenCaptureService: @unchecked Sendable {
    private let lock = NSLock()
    private var cachedDisplays: [CGDirectDisplayID: SCDisplay] = [:]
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

    private func cachedDisplay(for displayID: CGDirectDisplayID) -> SCDisplay? {
        lock.lock()
        defer { lock.unlock() }
        return cachedDisplays[displayID]
    }

    private func updateCachedDisplays(_ map: [CGDirectDisplayID: SCDisplay]) {
        lock.lock()
        cachedDisplays = map
        lock.unlock()
    }

    func verifyLiveAccess() async -> Bool {
        if CGPreflightScreenCaptureAccess() {
            return true
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            var map: [CGDirectDisplayID: SCDisplay] = [:]
            for d in content.displays {
                map[d.displayID] = d
            }
            updateCachedDisplays(map)
            return true
        } catch {
            return false
        }
    }

    private func resolveDisplay(for displayID: CGDirectDisplayID, forceRefresh: Bool = false) async throws -> SCDisplay {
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
        updateCachedDisplays(map)

        guard let display = map[displayID] else {
            throw ScreenCaptureError.displayNotFound
        }
        return display
    }

    func captureRegion(_ region: SelectedScreenRegion) async throws -> CGImage {
        let display = try await resolveDisplay(for: region.displayID)
        do {
            return try await capture(region: region, on: display)
        } catch let err as ScreenCaptureError {
            throw err
        } catch {
            // Retry once with refreshed display cache in case display config changed
            let refreshed = try await resolveDisplay(for: region.displayID, forceRefresh: true)
            return try await capture(region: region, on: refreshed)
        }
    }

    private func capture(region: SelectedScreenRegion, on display: SCDisplay) async throws -> CGImage {
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.sourceRect = region.displayLocalTopLeftRect
        config.width = max(1, Int(round(region.displayLocalTopLeftRect.width * region.scaleFactor)))
        config.height = max(1, Int(round(region.displayLocalTopLeftRect.height * region.scaleFactor)))
        config.scalesToFit = false
        config.showsCursor = false

        do {
            return try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
        } catch {
            if PermissionService.isPermissionDeniedError(error) {
                throw ScreenCaptureError.permissionDenied
            }
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }
    }
}
