<p align="center">
  <img src="Packaging/AppIconSource.png" alt="SniperHAT Logo" width="128" height="128" />
</p>

<h1 align="center">SniperHAT</h1>

<p align="center">
  <strong>Fast, Private, Local Screen, Image &amp; Clipboard OCR Utility for macOS &amp; Windows</strong><br/>
  Created by <a href="https://github.com/swapnil-exxe"><strong>Swapnil (@swapnil-exxe)</strong></a> • Copyright © 2026 Swapnil. All Rights Reserved.
</p>

---

## What SniperHAT Does

**SniperHAT** lets you capture and copy text from anywhere on your screen, images, or clipboard **100% locally and offline**:

- **Press a shortcut (`⌃⇧S` on Mac / `Ctrl+Shift+S` on Windows) → drag a box over any screen text → recognized text is copied to your clipboard immediately.**
- **Fast & Private by Default**: Uses **Apple Vision** (`.fast` mode) on macOS and **Windows OCR (`Windows.Media.Ocr`)** on Windows — no cloud servers, no accounts, no telemetry, and no screenshots saved.
- **Multi-Region Capture**: Select multiple areas in one session, undo (`⌘Z` / `Backspace`), and copy them combined in order.
- **Clipboard OCR & Watch Mode**: Extract text from copied images without overwriting copied text, or enable opt-in Watch Mode to monitor clipboard images.
- **Smart Formatting & Tables**: Toggle **Ignore Line Breaks** (preserving paragraphs) and **Table Detection** (`Automatic`, `Tab-Separated` for spreadsheets, `Plain Text`, `Off`).
- **Automation, Custom Words & History**: Opt-in text-only local history, custom vocabulary hints, QR/text URL opening, `{text}` URL schemes, and macOS Shortcuts integration.
- **Liquid Glass UI**: Zero-library WebGL2 refractive Liquid Glass panels with Light & Dark mode support and smooth Apple-style animations.

---

## Download & Install (One-Click or Terminal)

### Option 1 — One-Click Direct Download
| Platform | Direct Download | How to Run |
| --- | --- | --- |
| **macOS** (Apple Silicon / macOS 14+) | [**Download `SniperHAT.dmg`**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest/download/SniperHAT.dmg) | Double-click `.dmg`, drag **SniperHAT** to **Applications**, and open |
| **Windows** (Windows 10/11 x64) | [**Download `SniperHAT.exe`**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest/download/SniperHAT.exe) | Double-click `SniperHAT.exe` to run directly (self-contained) |

> **All Releases**: [github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases)
> **macOS Gatekeeper Note**: Because `SniperHAT.dmg` is not notarized with a paid Apple Developer ID certificate, macOS may show *"Apple could not verify SniperHAT"* on first launch. Click **Done**, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** (or run `xattr -dr com.apple.quarantine /Applications/SniperHAT.app`).

### Option 2 — Terminal / PowerShell One-Line Download & Run

**macOS (download `.dmg` and open):**
```bash
curl -L -o ~/Downloads/SniperHAT.dmg "https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest/download/SniperHAT.dmg" && open ~/Downloads/SniperHAT.dmg
```

**macOS (build from source):**
```bash
git clone https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC.git && cd OCR-TEXT-FOR-MAC && ./scripts/build_app.sh && open build/SniperHAT.app
```

**Windows (PowerShell — download `.exe` and run):**
```powershell
Invoke-WebRequest -Uri "https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest/download/SniperHAT.exe" -OutFile "$env:USERPROFILE\Downloads\SniperHAT.exe"; Start-Process "$env:USERPROFILE\Downloads\SniperHAT.exe"
```

**Windows (build from source with .NET 8 SDK):**
```powershell
git clone https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC.git; cd OCR-TEXT-FOR-MAC; dotnet publish windows\SniperHAT.Windows\SniperHAT.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o dist-win; .\dist-win\SniperHAT.exe
```

---

## End-to-End File & Data Flow

```text
Global Shortcut (ShortcutService / HotKeyService) or Menu Bar / System Tray
        │
        ▼
Permission Check (macOS: PermissionService — CGPreflightScreenCaptureAccess)
        │
        ▼
Multi-Display Selection Overlay (SelectionOverlayController / SelectionOverlayForm)
        │  [Esc cancels | Drag selects | Multi-region: Undo, Enter/Finish]
        ▼
Region Pixel Capture (ScreenCaptureService — ScreenCaptureKit / CopyFromScreen)
        │
        ▼
Local OCR Engine (VisionOCREngine [.fast default] / TesseractOCREngine / WindowsOcrService)
        │
        ▼
Text Formatting (TextFormatter — Line Breaks & Table Detection)
        │
        ▼
Immediate Clipboard Write (ClipboardService) ──► Floating HUD (HUDToastView / ToastWindow)
        │
        └──► Async Post-Capture (non-blocking):
             • Audio Feedback (SoundAndNotificationService — capture_success.mp3)
             • Opt-In Local History (HistoryService — text only, never screenshots)
             • Opt-In Automation (AutomationService — URLs, QR URLs, {text} schemes, Shortcuts)
```

---

## Project Structure & File Map

### macOS App (`Sources/SniperHAT/` + `Packaging/` + `scripts/`)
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
| `Sources/SniperHAT/Services/PermissionService.swift` | Screen Recording status check, auto-refresh on activation, System Settings deep link |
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
| `Sources/SniperHAT/UI/PermissionGuideView.swift` | Screen Recording permission guide with Refresh, Open Settings, and Quit & Reopen |
| `Sources/SniperHAT/UI/Settings/*.swift` | Settings tabs: `General`, `Shortcuts`, `Automation`, `Custom Words`, `Tesseract`, `AI & Privacy`, `About` |

### Windows App (`windows/SniperHAT.Windows/`)
| Path | Responsibility |
| --- | --- |
| `SniperHAT.Windows.csproj` | `.NET 8` (`net8.0-windows10.0.19041.0`) WPF + WinForms + WinRT OCR project |
| `Assets/AppIcon.ico` | Multi-resolution Windows icon generated from `AppIconSource.png` |
| `App.xaml.cs` | System tray (`NotifyIcon`), menu actions, and capture orchestration |
| `Services/HotKeyService.cs` | Win32 `RegisterHotKey` (`Ctrl+Shift+S`) |
| `Services/ScreenCaptureService.cs` | Multi-monitor DPI-aware screen capture (`CopyFromScreen`) |
| `Services/WindowsOcrService.cs` | Local `Windows.Media.Ocr` recognition |
| `Services/TextFormatter.cs` | Line-break and table formatting |
| `Services/WatchModeService.cs` | Opt-in clipboard image monitor |
| `Services/HistoryService.cs` | Opt-in local text history (`%APPDATA%\SniperHAT\history.json`) |
| `Services/AutomationService.cs` | URL opening, `{text}` schemes, and Windows startup toggle |
| `UI/SelectionOverlayForm.cs` | Multi-monitor selection overlay (single & multi-region) |
| `UI/SettingsWindow.xaml(.cs)` | Settings tabs: `General`, `Automation`, `History`, `About` |
| `UI/ToastWindow.xaml(.cs)` | Non-focus-stealing floating confirmation toast |

### Tests, CI & Docs
| Path | Responsibility |
| --- | --- |
| `Tests/SniperHATTests/*.swift` | Swift Testing unit tests & OCR performance benchmarks |
| `.github/workflows/release.yml` | Automated macOS (`.dmg`) & Windows (`.exe`) GitHub Release workflow |
| `docs/CLOVA_DTRB_EVALUATION.md` | Technical evaluation of Clova DTRB vs. Apple Vision |

---

## Settings & Themes

### Settings Tabs (macOS)
1. **General**: Start at Login, Play Sounds (`capture_success.mp3`), Show Recognized Text Notification, Show Menu Bar Icon, 4 Menu Bar Icon styles, **Fast Recognition (Default)** vs. High-Accuracy Mode, Primary Language, Ignore Line Breaks, Table Detection, Watch Mode Behavior, and Screen Recording Permission status.
2. **Shortcuts**: Recordable global shortcuts for Screen/Clipboard/Multi-Region/Automation with conflict detection, plus **Quick Action (`⌥+Click` on menu bar icon)**.
3. **Automation**: Opt-in URL opening (from text or QR codes), custom `{text}` URL scheme builder with live preview & Append New Line, and macOS Shortcuts picker.
4. **Custom Words**: Comma-separated vocabulary hints passed locally to Apple Vision.
5. **Tesseract**: Optional local `tesseract` CLI toggle with searchable language pack downloader and progress indicator.
6. **AI & Privacy**: Explains SniperHAT’s 100% local offline architecture (no cloud AI, no telemetry, no accounts).
7. **About**: Version, creator attribution (**Swapnil / `@swapnil-exxe`**), GitHub links, and copyright notice.

### Permissions & Code-Signing Note (macOS)
- SniperHAT requires **Screen Recording** permission (`System Settings → Privacy & Security → Screen & System Audio Recording`).
- Local builds without a Developer ID / Apple Development certificate in Keychain use ad-hoc signing (`TeamIdentifier=not set`), which binds macOS TCC permission to each build’s `cdhash`. Signing with a stable certificate (`SIGNING_IDENTITY`) preserves TCC permission across rebuilds.

---

## Ownership, Copyright & License

**Copyright © 2026 Swapnil ([github.com/swapnil-exxe](https://github.com/swapnil-exxe)). All rights reserved.**

See [LICENSE](LICENSE) for full terms. The SniperHAT name, logo (`Packaging/AppIconSource.png`), and original source code are the intellectual property of **Swapnil (`@swapnil-exxe`)** and may not be copied, rebranded, or redistributed without explicit written permission.
