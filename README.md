<p align="center">
  <img src="Packaging/AppIconSource.png" alt="SniperHAT Logo" width="128" height="128" />
</p>

<h1 align="center">SniperHAT</h1>

<p align="center">
  <strong>Native macOS Screen, Image &amp; Clipboard OCR Utility</strong><br/>
  Created by <a href="https://github.com/swapnil-exxe"><strong>Swapnil (@swapnil-exxe)</strong></a> • Copyright © 2026 Swapnil. All Rights Reserved.
</p>

---

**SniperHAT** is a fast, lightweight, privacy-first macOS menu bar utility built in **Swift** and **SwiftUI**. Press a global shortcut (default `⌃⇧S`) or click **Capture Text**, drag over any text on any display, and SniperHAT recognizes it **locally on your Mac** and copies it straight to your clipboard.

---

## End-to-End File & Data Flow

```text
Global Shortcut (ShortcutService) or Menu Bar (AppDelegate)
        │
        ▼
Permission Check (PermissionService — CGPreflightScreenCaptureAccess)
        │
        ▼
Multi-Display Selection Overlay (SelectionOverlayController + DisplayGeometry)
        │  [Esc cancels | Drag selects | Multi-region: ⌘Z Undo, ↩ Finish]
        ▼
Region Pixel Capture (ScreenCaptureService — ScreenCaptureKit + SCDisplay cache)
        │
        ▼
Local OCR Engine (VisionOCREngine [.fast default] or optional TesseractOCREngine)
        │
        ▼
Text Formatting (TextFormatter — Line Breaks & Table Detection)
        │
        ▼
Immediate Clipboard Write (ClipboardService) ──► Floating HUD (HUDToastView)
        │
        └──► Async Post-Capture (non-blocking):
             • Custom Audio Feedback (SoundAndNotificationService — capture_success.mp3)
             • Opt-In Local History (HistoryService — text only, never screenshots)
             • Opt-In Automation (AutomationService — URLs, QR URLs, {text} schemes, Shortcuts)
```

---

## Project Structure & File Map

| Path | Responsibility |
| --- | --- |
| `Package.swift` | SwiftPM manifest (`macOS 14+`), framework links, and bundled resources (`LiquidGlass`, `capture_success.mp3`) |
| `Packaging/Info.plist` | App metadata (`com.sniperhat.app`, `LSUIElement`, Screen Recording & Apple Events usage descriptions) |
| `Packaging/AppIconSource.png` | `1024×1024` RGBA SniperHAT squircle logo (transparent outer background) |
| `scripts/generate_icon.swift` | Generates multi-resolution `AppIcon.icns` (`16×16` to `512×512@2x`) from `AppIconSource.png` |
| `scripts/build_app.sh` | Builds release binary, generates `AppIcon.icns`, packages `build/SniperHAT.app`, and signs the bundle |
| `Sources/SniperHAT/App/SniperHATApp.swift` | SwiftUI `@main` entry point with `AppDelegate` adaptor |
| `Sources/SniperHAT/App/AppDelegate.swift` | Menu bar `NSStatusItem`, Option-click Quick Action, dynamic menu, and clean shutdown |
| `Sources/SniperHAT/App/AppState.swift` | Lazy service coordinator, capture orchestration, concurrent multi-region OCR, and window management |
| `Sources/SniperHAT/Capture/DisplayGeometry.swift` | AppKit bottom-left ↔ ScreenCaptureKit top-left coordinate & Retina scale conversion |
| `Sources/SniperHAT/Capture/ScreenCaptureService.swift` | `ScreenCaptureKit` (`SCScreenshotManager`) capture with `SCDisplay` caching and auto-invalidation |
| `Sources/SniperHAT/Capture/SelectionOverlayController.swift` | Multi-display borderless selection overlay, single & multi-region HUD, and immediate `Esc` cancellation |
| `Sources/SniperHAT/OCR/OCREngine.swift` | `OCREngine` protocol, `OCROptions`, `OCRResult`, `OCRTextBlock`, and typed errors |
| `Sources/SniperHAT/OCR/VisionOCREngine.swift` | Local Apple Vision OCR (`.fast` default, `.accurate` optional, custom words, QR detection, cached languages) |
| `Sources/SniperHAT/OCR/TesseractOCREngine.swift` | Optional local `tesseract` CLI runner & `.traineddata` pack manager (`tessdata_fast`) |
| `Sources/SniperHAT/OCR/TextFormatter.swift` | Smart line-break joining (preserving paragraphs) and table detection (`Automatic`, `Tab-Separated`, `Plain Text`, `Off`) |
| `Sources/SniperHAT/Services/ClipboardService.swift` | Reads clipboard images (`NSImage`/`PNG`/`TIFF`) with SHA-256 fingerprinting; writes recognized text safely |
| `Sources/SniperHAT/Services/WatchModeService.swift` | Opt-in clipboard image watcher (`Ask Before Copying` or `Copy Automatically`) |
| `Sources/SniperHAT/Services/ShortcutService.swift` | Carbon `RegisterEventHotKey` global shortcuts (6 actions) with conflict detection |
| `Sources/SniperHAT/Services/PermissionService.swift` | Screen Recording status check, one-time prompt guard, auto-refresh on app activation, System Settings deep link |
| `Sources/SniperHAT/Services/HistoryService.swift` | Opt-in text-only local history (`~/Library/Application Support/SniperHAT/history.json`) |
| `Sources/SniperHAT/Services/AutomationService.swift` | URL opening (text/QR), `{text}` URL scheme templates, and `/usr/bin/shortcuts` integration |
| `Sources/SniperHAT/Services/SoundAndNotificationService.swift` | Custom `capture_success.mp3` playback and optional system notifications |
| `Sources/SniperHAT/Services/LoginItemService.swift` | `SMAppService.mainApp` Start at Login registration |
| `Sources/SniperHAT/Settings/AppSettings.swift` | `UserDefaults`-backed settings store (privacy-first defaults) |
| `Sources/SniperHAT/UI/DesignSystem.swift` | SniperHAT theme, translucent `GlassSectionCard`, and `AnimatedWindowDelegate` open/close springs |
| `Sources/SniperHAT/UI/RefractiveGlassBackground.swift` | Non-interactive `WKWebView` (`hitTest -> nil`) hosting WebGL2 Liquid Glass with occlusion-based auto-pause |
| `Sources/SniperHAT/Resources/LiquidGlass/liquid-glass.js` | Zero-library WebGL2 SDF refraction shader (rim bend, RGB dispersion, pointer-tracked edge highlight, CSS fallback) |
| `Sources/SniperHAT/Resources/LiquidGlass/host.html` | Offline HTML host for `liquid-glass.js` |
| `Sources/SniperHAT/UI/HUDToastView.swift` | Non-focus-stealing animated floating HUD toast (`Text copied`, `No text found`, Watch Mode prompts) |
| `Sources/SniperHAT/UI/MenuBarIconGenerator.swift` | 4 original template menu bar icons (Light & Dark menu bar support + Watch Mode indicator) |
| `Sources/SniperHAT/UI/HistoryWindowView.swift` | Searchable text-only history window with Copy & Delete History |
| `Sources/SniperHAT/UI/PermissionGuideView.swift` | Screen Recording permission guide with Refresh, Open Settings, and one-click Quit & Reopen |
| `Sources/SniperHAT/UI/Settings/*.swift` | Settings tabs: `General`, `Shortcuts`, `Automation`, `Custom Words`, `Tesseract`, `AI & Privacy`, `About` |
| `Tests/SniperHATTests/*.swift` | Swift Testing unit tests & OCR performance benchmarks |
| `docs/CLOVA_DTRB_EVALUATION.md` | Technical evaluation of Clova DTRB vs. Apple Vision |

---

## Features, Settings & Themes

### Menu Bar Actions
- **Capture Text** (`⌃⇧S` default) — Single-region screen OCR to clipboard
- **Capture Multiple Regions** — Select multiple areas with numbered badges, Undo (`⌘Z`), Finish (`↩`), Cancel (`⎋`)
- **Capture & Run Automation** — Capture and execute configured post-capture automation
- **Capture from Clipboard** — OCR clipboard images without overwriting unrelated clipboard text
- **Start / Stop Watch Mode** — Opt-in clipboard monitoring for new images
- **History** — Quick-copy recent captures or open the searchable History window
- **Ignore Line Breaks** — Join lines while preserving paragraph spacing
- **Table Detection** — `Automatic`, `Tab-Separated`, `Plain Text`, or `Off`

### Settings Tabs
1. **General**: Start at Login, Play Sounds (`capture_success.mp3`), Show Recognized Text Notification, Show Menu Bar Icon, 4 Menu Bar Icon styles, **Fast Recognition (Default)** vs. High-Accuracy Mode, Primary Language, Ignore Line Breaks, Table Detection, Watch Mode Behavior, and Screen Recording Permission status.
2. **Shortcuts**: Recordable global shortcuts for Screen/Clipboard/Multi-Region/Automation with conflict detection, plus **Quick Action (`⌥+Click` on menu bar icon)**.
3. **Automation**: Opt-in URL opening (from text or QR codes), custom `{text}` URL scheme builder with live preview & Append New Line, and macOS Shortcuts picker.
4. **Custom Words**: Comma-separated vocabulary hints passed locally to Apple Vision.
5. **Tesseract**: Optional local `tesseract` CLI toggle with searchable language pack downloader and progress indicator.
6. **AI & Privacy**: Explains SniperHAT’s 100% local offline architecture (no cloud AI, no telemetry, no accounts).
7. **About**: Version, creator attribution (**Swapnil / @swapnil-exxe**), GitHub links, and copyright notice.

### Visual Theme: Refractive Liquid Glass + Light & Dark Mode
- **Settings**, **History**, and **Permission Guide** windows use a zero-library **WebGL2 SDF refraction shader** (`liquid-glass.js`) behind native SwiftUI controls, with automatic **Light** and **Dark** appearance adaptation, pointer-tracked edge highlights, Apple-style open/close/tab spring animations, `prefers-reduced-motion` support, and automatic GPU pause when windows are hidden or closed.
- The **menu bar** and **screen-selection overlay** remain 100% pure native AppKit so capture stays fast and crisp.

---

## Download, Build & Run

### Download Prebuilt Apps (Direct Download — macOS & Windows)
- **macOS (Apple Silicon / macOS 14+)**: [**Download `SniperHAT.dmg`**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest/download/SniperHAT.dmg) — double-click the `.dmg`, drag **SniperHAT** to **Applications**, and open.
- **Windows 10/11 (x64)**: [**Download `SniperHAT.exe`**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest/download/SniperHAT.exe) — double-click `SniperHAT.exe` to run directly (self-contained, no installer needed).
- **All Releases**: [github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases)

*(Automated builds are produced by [`.github/workflows/release.yml`](.github/workflows/release.yml) on release tags `v*`.)*

### Build from Source — macOS (macOS 14.0+, Swift 6+)

```bash
git clone https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC.git
cd OCR-TEXT-FOR-MAC
./scripts/build_app.sh
open build/SniperHAT.app
```

- **Grant Permission**: On first capture, enable **SniperHAT** in `System Settings → Privacy & Security → Screen & System Audio Recording` and click **Quit & Reopen** if prompted.

### Build from Source — Windows (Windows 10/11, .NET 8 SDK)

```powershell
git clone https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC.git
cd OCR-TEXT-FOR-MAC
dotnet publish windows\SniperHAT.Windows\SniperHAT.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o dist-win
.\dist-win\SniperHAT.exe
```

- **Windows OCR**: Uses built-in `Windows.Media.Ocr` locally (no cloud calls, no extra runtime needed when published self-contained).
- **Windows Tray & Shortcut**: Runs in the system tray with `Ctrl + Shift + S` global shortcut, multi-monitor selection, clipboard OCR, Watch Mode, History, and `{text}` URL automation.

---

## Ownership, Copyright & License

**Copyright © 2026 Swapnil ([github.com/swapnil-exxe](https://github.com/swapnil-exxe)). All rights reserved.**

See [LICENSE](LICENSE) for full terms. The SniperHAT name, logo (`Packaging/AppIconSource.png`), and original source code are the intellectual property of **Swapnil (@swapnil-exxe)** and may not be copied, rebranded, or redistributed without explicit written permission.
