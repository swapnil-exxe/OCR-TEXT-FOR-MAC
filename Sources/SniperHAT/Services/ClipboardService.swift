import AppKit
import CoreGraphics
import CryptoKit
import Foundation

enum ClipboardContent {
    case image(CGImage, fingerprint: String)
    case textOnly
    case emptyOrUnsupported
}

@MainActor
final class ClipboardService {
    static let shared = ClipboardService()
    private let pasteboard = NSPasteboard.general

    var changeCount: Int {
        pasteboard.changeCount
    }

    func inspectImage() -> ClipboardContent {
        let types = pasteboard.types ?? []
        let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]

        for type in imageTypes {
            if types.contains(type), let data = pasteboard.data(forType: type),
               let nsImage = NSImage(data: data),
               let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                let hash = SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
                return .image(cgImage, fingerprint: hash)
            }
        }

        if let nsImage = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage,
           let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let tiffData = nsImage.tiffRepresentation ?? Data()
            let hash = SHA256.hash(data: tiffData).prefix(12).map { String(format: "%02x", $0) }.joined()
            return .image(cgImage, fingerprint: hash)
        }

        if types.contains(.string) || types.contains(.rtf) {
            return .textOnly
        }
        return .emptyOrUnsupported
    }

    @discardableResult
    func copyText(_ text: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    @discardableResult
    func copyImage(_ image: CGImage) -> Bool {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
        pasteboard.clearContents()
        return pasteboard.setData(pngData, forType: .png)
    }

    @discardableResult
    func copyImageAndText(image: CGImage, text: String) -> Bool {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            return copyText(text)
        }
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(pngData, forType: .png)
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}
