<p align="center">
  <img src="Packaging/AppIconSource.png" alt="SniperHAT Logo" width="120" height="120" />
</p>

<h1 align="center">SniperHAT</h1>

<p align="center">
  <strong>Fast, Private, Offline-First Screen, Image &amp; Clipboard OCR for macOS &amp; Windows</strong><br/>
  Built by <a href="https://github.com/swapnil-exxe"><strong>Swapnil Patil (@swapnil-exxe)</strong></a>
</p>

<p align="center">
  <a href="https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest">
    <img src="https://img.shields.io/badge/macOS-14%2B%20(Apple%20Silicon)-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14+" />
  </a>
  <a href="https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/latest">
    <img src="https://img.shields.io/badge/Windows-10%2F11%20(x64)-0078D4?style=for-the-badge&logo=windows&logoColor=white" alt="Windows 10/11" />
  </a>
  <img src="https://img.shields.io/badge/Privacy-100%25%20Local%20OCR-2EA043?style=for-the-badge" alt="100% Local OCR" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-All%20Rights%20Reserved-blue?style=for-the-badge" alt="License" />
  </a>
</p>

---

## Overview

**SniperHAT** extracts text from anything visible on your screen—code, videos, PDFs, images, wallpapers, or clipboard screenshots—**100% locally on your device**:

> **Press `⌃⇧S` (Mac) or `Ctrl+Shift+S` (Windows) → drag over any text → recognized text is copied to your clipboard immediately.**

### Key Capabilities
- **Fast Local OCR + Smart Fallbacks**: Uses **Apple Vision** on macOS and **Windows OCR (`Windows.Media.Ocr`)** on Windows. Standard UI text runs in Fast mode, while wallpapers, low-contrast/blurry crops, stylized fonts, and non-English scripts (such as Japanese, Marathi, Hindi, and more) automatically trigger local accuracy, sharpening, and contrast fallbacks.
- **Zero Cloud & Zero Telemetry**: No accounts, no analytics, no image uploads, and no screenshots saved to disk.
- **Multi-Region Capture**: Select multiple areas in one session, undo (`⌘Z` / `Backspace`), and copy everything combined in order.
- **Clipboard OCR & Watch Mode**: Recognize text from copied images without overwriting copied text, or enable opt-in Watch Mode to monitor new clipboard images.
- **Accurate Reading Order & Table Formatting**: Preserves top-to-bottom reading order, supports **Ignore Line Breaks** (preserving paragraphs), and **Table Detection** (`Automatic`, `Tab-Separated` for spreadsheets, `Plain Text`, `Off`).
- **Automation, Custom Words & History**: Opt-in text-only local history, custom vocabulary hints, QR/text URL opening, `{text}` URL schemes, and macOS Shortcuts integration.
- **Liquid Glass UI**: Lightweight WebGL2 refractive Liquid Glass settings interface with Light & Dark appearance support and minimal idle CPU/GPU usage.

---

## Download & Install

### Direct Download
| Platform | Installer / Binary | Size | Setup |
| --- | --- | --- | --- |
| **macOS** (Apple Silicon, macOS 14+) | [**Download `SniperHAT.dmg`**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/download/v1.0.7/SniperHAT.dmg) | **1.1 MB** (`2.2 MB` installed) | Open `.dmg`, drag **SniperHAT** into **Applications**, and launch (`open -a /Applications/SniperHAT.app`) |
| **Windows** (Windows 10/11 x64) | [**Download `SniperHAT.exe`**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/download/v1.0.7/SniperHAT.exe) | **178.6 MB** (self-contained) | Double-click `SniperHAT.exe` to run (no extra runtime needed) |

Browse all versions (including newer builds as they publish) on the [**Releases Page**](https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases).

> **macOS First-Launch Note**: Because `SniperHAT.dmg` is not notarized with a paid Apple Developer ID certificate, macOS may show *"Apple could not verify SniperHAT"* on first launch. Click **Done**, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** (or run `xattr -dr com.apple.quarantine /Applications/SniperHAT.app`).

### Terminal / Build from Source

<details>
<summary><strong>macOS & Windows CLI Commands</strong></summary>

**macOS — Download & Open `.dmg`:**
```bash
curl -L -o ~/Downloads/SniperHAT.dmg "https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/download/v1.0.7/SniperHAT.dmg" && open ~/Downloads/SniperHAT.dmg
```

**macOS — Build, Install & Launch `/Applications/SniperHAT.app`:**
```bash
git clone https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC.git && cd OCR-TEXT-FOR-MAC && ./scripts/build_app.sh && rm -rf /Applications/SniperHAT.app && cp -R build/SniperHAT.app /Applications/SniperHAT.app && open -a /Applications/SniperHAT.app
```

**Windows — Download & Run `.exe` (PowerShell):**
```powershell
Invoke-WebRequest -Uri "https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC/releases/download/v1.0.7/SniperHAT.exe" -OutFile "$env:USERPROFILE\Downloads\SniperHAT.exe"; Start-Process "$env:USERPROFILE\Downloads\SniperHAT.exe"
```

**Windows — Build from Source (.NET 8 SDK):**
```powershell
git clone https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC.git; cd OCR-TEXT-FOR-MAC; dotnet publish windows\SniperHAT.Windows\SniperHAT.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o dist-win; .\dist-win\SniperHAT.exe
```

</details>

---

## Capture & OCR Pipeline

```text
Global Shortcut (⌃⇧S / Ctrl+Shift+S) or Menu Bar / System Tray
        │
        ▼
Permission Check (macOS Screen Recording)
        │
        ▼
Multi-Display Selection Overlay (Esc cancels • Drag selects • Multi-region supported)
        │
        ▼
Region Pixel Capture (ScreenCaptureKit on macOS • CopyFromScreen on Windows)
        │
        ▼
Local OCR Engine (Fast pass → automatic Accurate / Sharpen / Contrast fallback if needed)
        │
        ▼
Text Formatting (Reading order, Line Breaks, Table Detection)
        │
        ▼
Instant Clipboard Copy ──► Non-blocking HUD Toast
        │
        └──► Optional Post-Capture (Sound, Text-Only History, URL/QR & Shortcuts Automation)
```

---

## Settings & Privacy

- **General**: Launch at login, sound feedback, HUD notifications, 4 menu bar icon styles, **Fast Recognition (Default)** vs. High-Accuracy Mode, primary language, line-break & table modes, Watch Mode behavior, and Screen Recording permission status.
- **Shortcuts**: Recordable global shortcuts for Screen, Clipboard, Multi-Region, and Automation actions with conflict detection, plus **Quick Action (`⌥+Click` on the menu bar icon)**.
- **Automation**: Opt-in URL opening (from text or QR codes), custom `{text}` URL scheme builder with live preview, and macOS Shortcuts integration.
- **Custom Words**: Local vocabulary hints for specialized names, brands, and technical terms.
- **Tesseract (Optional)**: Optional local `tesseract` CLI engine with searchable language pack downloads.
- **AI & Privacy**: 100% offline default workflow with no cloud AI, no accounts, and no telemetry.

### macOS Screen Recording Permission & Persistent Code Signing
SniperHAT requires **Screen Recording** permission (`System Settings → Privacy & Security → Screen & System Audio Recording`). Ad-hoc builds without a certificate (`TeamIdentifier=not set`) bind macOS TCC permission to each build's binary hash (`cdhash`), which forces macOS to ask again after every rebuild. Creating a local Keychain signing certificate once preserves your permission across rebuilds:

1. **Open Keychain Access**: Press `⌘ + Space`, search **Keychain Access**, and open it (click **Open Keychain Access** if macOS prompts you).
2. **Open Certificate Assistant**: In the top menu bar, click **Keychain Access → Certificate Assistant → Create a Certificate…**.
3. **Configure the Certificate**:
   - **Name**: `SniperHAT Signin`
   - **Identity Type**: `Self-Signed Root`
   - **Certificate Type**: `Code Signing`
   - Click **Create** (store it in the **login** keychain when prompted) and click **Done**.
4. **Verify in Terminal**:
   ```bash
   security find-identity -p codesigning
   ```
   Confirm `"SniperHAT Signin"` is listed.
5. **Build, Sign & Install to Applications**:
   ```bash
   SIGNING_IDENTITY="SniperHAT Signin" ./scripts/build_app.sh
   rm -rf /Applications/SniperHAT.app && cp -R build/SniperHAT.app /Applications/SniperHAT.app
   open -a /Applications/SniperHAT.app
   ```
   *(Note: `scripts/build_app.sh` also auto-detects the first Keychain code-signing identity if `SIGNING_IDENTITY` is omitted.)*
6. **Grant Permission Once**: Enable **SniperHAT** in **System Settings → Privacy & Security → Screen & System Audio Recording**. Future rebuilds signed with the same certificate will keep permission connected automatically.

---

## Author & License

**Copyright © 2026 Swapnil Patil ([@swapnil-exxe](https://github.com/swapnil-exxe)). All rights reserved.**

See [LICENSE](LICENSE) for full terms. The SniperHAT name, logo, and original source code are the intellectual property of **Swapnil Patil (`@swapnil-exxe`)** and may not be copied, rebranded, or redistributed without explicit written permission.
