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
        context.coordinator.startMonitors(for: webView)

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
        coordinator.stopMonitors()
        webView.evaluateJavaScript("window.__sniperGlass?.destroy();", completionHandler: nil)
        webView.stopLoading()
        webView.navigationDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var isLoaded = false
        var theme: String = "dark"
        var shapes: [GlassShapeDescriptor] = []
        private var mouseMonitor: Any?
        private var occlusionObserver: NSObjectProtocol?
        private var lastPointer: CGPoint = .zero
        private var isPaused = false

        deinit {
            stopMonitors()
        }

        func startMonitors(for webView: WKWebView) {
            stopMonitors()
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self, weak webView] event in
                guard let self, let webView, self.isLoaded, !self.isPaused,
                      let win = webView.window, win.isVisible, event.window === win else {
                    return event
                }
                let local = webView.convert(event.locationInWindow, from: nil)
                if abs(local.x - self.lastPointer.x) < 2, abs(local.y - self.lastPointer.y) < 2 {
                    return event
                }
                self.lastPointer = local
                let flippedY = webView.bounds.height - local.y
                let js = "window.__sniperGlass?.set({pointer:{x:\(local.x),y:\(flippedY)}});"
                webView.evaluateJavaScript(js, completionHandler: nil)
                return event
            }

            occlusionObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: nil,
                queue: .main
            ) { [weak self, weak webView] notification in
                guard let self, let webView,
                      let win = webView.window,
                      (notification.object as? NSWindow) === win else { return }
                let visible = win.isVisible && win.occlusionState.contains(.visible)
                self.setPaused(!visible, on: webView)
            }
        }

        func stopMonitors() {
            if let monitor = mouseMonitor {
                NSEvent.removeMonitor(monitor)
                mouseMonitor = nil
            }
            if let occlusionObserver {
                NotificationCenter.default.removeObserver(occlusionObserver)
                self.occlusionObserver = nil
            }
        }

        private func setPaused(_ paused: Bool, on webView: WKWebView) {
            guard isPaused != paused else { return }
            isPaused = paused
            guard isLoaded else { return }
            webView.evaluateJavaScript("window.__sniperGlass?.set({paused:\(paused ? "true" : "false")});", completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            let visible = (webView.window?.isVisible ?? true) && (webView.window?.occlusionState.contains(.visible) ?? true)
            isPaused = !visible
            pushState(to: webView)
        }

        func pushState(to webView: WKWebView) {
            guard isLoaded else { return }
            let shapesPayload = shapes.prefix(12).map { s in
                "{\"x\":\(s.x),\"y\":\(s.y),\"width\":\(s.width),\"height\":\(s.height),\"radius\":\(s.radius)}"
            }.joined(separator: ",")
            let js = "window.__sniperGlass?.set({theme:'\(theme)',paused:\(isPaused ? "true" : "false"),shapes:[\(shapesPayload)]});"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}
