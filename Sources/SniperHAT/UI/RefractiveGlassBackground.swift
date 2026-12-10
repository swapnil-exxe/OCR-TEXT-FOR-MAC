import AppKit
import SwiftUI
import WebKit

struct GlassShapeDescriptor: Equatable {
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    let radius: CGFloat
}

final class NonInteractiveGlassWebView: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override var acceptsFirstResponder: Bool {
        false
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        false
    }
}

struct RefractiveGlassBackground: NSViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme
    var shapes: [GlassShapeDescriptor]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NonInteractiveGlassWebView {
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true

        let webView = NonInteractiveGlassWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = context.coordinator

        context.coordinator.theme = colorScheme == .light ? "light" : "dark"
        context.coordinator.shapes = shapes
        context.coordinator.startPointerMonitor(for: webView)

        if let hostURL = Bundle.module.url(forResource: "host", withExtension: "html", subdirectory: "LiquidGlass") {
            let readAccessDir = hostURL.deletingLastPathComponent()
            webView.loadFileURL(hostURL, allowingReadAccessTo: readAccessDir)
        }

        return webView
    }

    func updateNSView(_ webView: NonInteractiveGlassWebView, context: Context) {
        let nextTheme = colorScheme == .light ? "light" : "dark"
        if context.coordinator.theme != nextTheme || context.coordinator.shapes != shapes {
            context.coordinator.theme = nextTheme
            context.coordinator.shapes = shapes
            context.coordinator.pushState(to: webView)
        }
    }

    static func dismantleNSView(_ webView: NonInteractiveGlassWebView, coordinator: Coordinator) {
        coordinator.stopPointerMonitor()
        webView.evaluateJavaScript("window.__sniperGlass?.destroy();", completionHandler: nil)
        webView.stopLoading()
        webView.navigationDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var isLoaded = false
        var theme: String = "dark"
        var shapes: [GlassShapeDescriptor] = []
        private var mouseMonitor: Any?

        func startPointerMonitor(for webView: WKWebView) {
            stopPointerMonitor()
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self, weak webView] event in
                guard let self, let webView, self.isLoaded,
                      let win = webView.window, event.window === win else {
                    return event
                }
                let local = webView.convert(event.locationInWindow, from: nil)
                let flippedY = webView.bounds.height - local.y
                let js = "window.__sniperGlass?.set({pointer:{x:\(local.x),y:\(flippedY)}});"
                webView.evaluateJavaScript(js, completionHandler: nil)
                return event
            }
        }

        func stopPointerMonitor() {
            if let monitor = mouseMonitor {
                NSEvent.removeMonitor(monitor)
                mouseMonitor = nil
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            pushState(to: webView)
        }

        func pushState(to webView: WKWebView) {
            guard isLoaded else { return }
            let shapesPayload = shapes.prefix(12).map { s in
                "{\"x\":\(s.x),\"y\":\(s.y),\"width\":\(s.width),\"height\":\(s.height),\"radius\":\(s.radius)}"
            }.joined(separator: ",")
            let js = "window.__sniperGlass?.set({theme:'\(theme)',shapes:[\(shapesPayload)]});"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}
