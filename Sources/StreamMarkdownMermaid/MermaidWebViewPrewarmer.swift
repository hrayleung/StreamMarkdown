import AppKit
import WebKit
import os

@MainActor
public enum MermaidWebViewPrewarmer {
    private static var hasPrewarmed = false
    private static var retainedWarmupViews: [WKWebView] = []
    nonisolated private static let prewarmRequested = OSAllocatedUnfairLock(initialState: false)

    nonisolated public static func requestPrewarm() {
        let alreadyRequested = prewarmRequested.withLock { requested -> Bool in
            if requested { return true }
            requested = true
            return false
        }
        guard !alreadyRequested else { return }
        Task { @MainActor in
            prewarmIfNeeded()
        }
    }

    public static func prewarmIfNeeded() {
        if hasPrewarmed { return }
        hasPrewarmed = true
        guard let url = Bundle.streamMarkdownMermaidResources.url(forResource: "mermaid-template", withExtension: "html") else { return }
        let webView = WKWebView(frame: NSRect(x: -10_000, y: -10_000, width: 1, height: 1))
        webView.setValue(false, forKey: "drawsBackground")
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        retainedWarmupViews.append(webView)
    }
}
