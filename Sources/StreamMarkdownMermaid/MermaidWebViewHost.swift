import AppKit
import SwiftUI
import WebKit

struct MermaidWebViewHost: NSViewRepresentable {
    let payload: String
    @Binding var height: CGFloat

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController = WKUserContentController()
        config.userContentController.add(context.coordinator, name: "heightChanged")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.heightBinding = $height
        context.coordinator.pendingPayload = payload

        if let url = Bundle.streamMarkdownMermaidResources.url(forResource: "mermaid-template", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.heightBinding = $height
        if context.coordinator.lastPayload != payload {
            context.coordinator.lastPayload = payload
            if context.coordinator.isReady {
                context.coordinator.dispatchRender(into: webView, payload: payload)
            } else {
                context.coordinator.pendingPayload = payload
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "heightChanged")
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.loadHTMLString("", baseURL: nil)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var heightBinding: Binding<CGFloat>?
        var pendingPayload: String?
        var lastPayload: String?
        var isReady = false

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            if let pending = pendingPayload {
                pendingPayload = nil
                dispatchRender(into: webView, payload: pending)
            }
        }

        func dispatchRender(into webView: WKWebView, payload: String) {
            webView.callAsyncJavaScript(
                "window.renderMermaid(payload)",
                arguments: ["payload": payload],
                in: nil,
                in: .page,
                completionHandler: nil
            )
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "heightChanged",
                  let value = message.body as? NSNumber else { return }
            let h = CGFloat(truncating: value)
            guard let binding = heightBinding, abs(binding.wrappedValue - h) > 0.5 else { return }
            DispatchQueue.main.async {
                binding.wrappedValue = h
            }
        }
    }
}
