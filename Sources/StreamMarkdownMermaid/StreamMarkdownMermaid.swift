import StreamMarkdown
import SwiftUI

public extension MermaidBlockRenderer {
    static var webView: MermaidBlockRenderer {
        MermaidBlockRenderer(
            prewarm: { MermaidWebViewPrewarmer.requestPrewarm() },
            makeView: { source in AnyView(MermaidBlockView(source: source)) }
        )
    }
}

public enum StreamMarkdownMermaid {
    public static func install() {
        MarkdownMermaidRegistry.defaultRenderer = .webView
    }
}

public extension View {
    func markdownMermaidRenderingEnabled(_ enabled: Bool = true) -> some View {
        markdownMermaidRenderer(enabled ? .webView : nil)
    }
}
