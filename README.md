# SniperHAT

A fast, native, privacy-first macOS menu bar utility for capturing text from your screen, images, and clipboard — powered by **Apple Vision** and **ScreenCaptureKit**.

## Features

- **Core Screen-to-Clipboard OCR**: Press your global shortcut (default `⌃⇧S`) or choose **Capture Text** from the menu bar, drag a selection across any display, and SniperHAT recognizes text locally and copies it to your clipboard with a non-intrusive Liquid Glass HUD confirmation.
- **Multi-Display & Retina Support**: Accurate coordinate mapping across multiple displays, scaling factors, and screen arrangements.
- **Multi-Region Capture**: Select multiple regions in one session with live region badges, Undo (`⌘Z` / Backspace), Finish & Copy (`↩`), and Cancel (`⎋`).
- **Clipboard OCR & Watch Mode**: Run OCR on clipboard images without overwriting unrelated clipboard text, or enable opt-in **Watch Mode** (Ask Before Copying or Copy Automatically).
- **Formatting & Table Detection**: Toggle **Ignore Line Breaks** (preserving paragraph breaks) and choose **Table Detection** modes (`Automatic`, `Tab-Separated`, `Plain Text`, `Off`).
- **Global Shortcuts & Quick Action**: Record up to 6 global shortcuts with conflict detection, plus configure **Option-Click** on the menu bar icon.
- **Custom Words**: Provide comma-separated domain vocabulary hints to Apple Vision.
- **Optional Local Tesseract Engine**: Search, download, and manage `.traineddata` language packs for specialized languages not covered by Apple Vision (requires local `tesseract` CLI; downloads use the internet while OCR runs locally).
- **Opt-In History**: Disabled by default. When enabled, stores recognized text only (never screenshots) locally in `~/Library/Application Support/SniperHAT/history.json`.
- **Automation (Opt-In)**: Open URLs from recognized text or QR codes, trigger custom `{text}` URL schemes, or run a macOS Shortcut after capture.

## Privacy

- **100% Local & Offline by Default**: Screen captures are held in memory only during OCR and discarded immediately.
- **No Cloud AI, Telemetry, or Accounts**: Remote AI OCR and LLM text-rewriting are intentionally omitted so screen content is never sent to external servers.

## Requirements & Permissions

- **macOS 14.0+** (Sonoma or later)
- **Swift 6.0+ / CommandLineTools** (no full Xcode installation required to build via SwiftPM)
- **Screen Recording Permission**: Required by macOS to capture selected screen regions (`System Settings → Privacy & Security → Screen Recording`).

## Build & Run

```bash
# Build and run unit tests
swift test

# Build release .app bundle
./scripts/build_app.sh

# Launch SniperHAT
open build/SniperHAT.app
```

## Architecture

- `Sources/SniperHAT/App/` — App lifecycle, menu bar status item, and `AppState` coordinator
- `Sources/SniperHAT/Capture/` — `DisplayGeometry`, `ScreenCaptureService` (`ScreenCaptureKit`), and `SelectionOverlayController`
- `Sources/SniperHAT/OCR/` — `OCREngine` protocol, `VisionOCREngine`, `TesseractOCREngine`, and `TextFormatter`
- `Sources/SniperHAT/Services/` — `ClipboardService`, `WatchModeService`, `ShortcutService`, `PermissionService`, `HistoryService`, `AutomationService`, `SoundAndNotificationService`, `LoginItemService`
- `Sources/SniperHAT/Settings/` — `AppSettings` (`UserDefaults` persistence)
- `Sources/SniperHAT/UI/` — Liquid Glass UI components, Settings tabs, History window, HUD toast, and Permission guide
