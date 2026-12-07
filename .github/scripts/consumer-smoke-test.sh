#!/usr/bin/env bash
set -euo pipefail

# Verifies that an external SwiftPM consumer can compile against all three
# library products WITHOUT @testable and exercise the streaming, math,
# syntax-highlighting, and Mermaid code paths at runtime.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/Sources/ConsumerSmoke"

cat > "$TMP_DIR/Package.swift" <<EOF
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ConsumerSmoke",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "$REPO_ROOT")
    ],
    targets: [
        .executableTarget(
            name: "ConsumerSmoke",
            dependencies: [
                .product(name: "StreamMarkdown", package: "StreamMarkdown"),
                .product(name: "StreamMarkdownCore", package: "StreamMarkdown"),
                .product(name: "StreamMarkdownMermaid", package: "StreamMarkdown")
            ]
        )
    ]
)
EOF

cat > "$TMP_DIR/Sources/ConsumerSmoke/ConsumerSmoke.swift" <<'EOF'
import AppKit
import Foundation
import SwiftUI
import StreamMarkdown
import StreamMarkdownCore
import StreamMarkdownMermaid

final class TestHost: NSScrollView, MarkdownVerticalScrollHost {}

@MainActor
func exerciseCompileTimePublicAPIs() {
    // Themes and syntax styling.
    let defaultTheme = MarkdownTheme.default
    let customTheme = MarkdownTheme.system(
        bodySize: 15,
        bodyFontFamily: "New York",
        codeFontFamily: "SF Mono",
        codeSizeMultiplier: 0.88
    )
    let syntaxTheme = MarkdownSyntaxTheme()
    let syntaxPalette = MarkdownSyntaxPalette.default
    _ = syntaxTheme
    _ = syntaxPalette

    // Selection actions, highlights, and action handlers.
    let actions = MarkdownSelectionActions(
        onQuote: { _ in },
        onHighlight: { _ in },
        onRemoveHighlights: { _ in }
    )
    let handlers = MarkdownActionHandlers(
        onOpenURL: { _ in true },
        onCopyText: { _ in }
    )
    let highlight = MarkdownTextHighlight(
        startOffset: 0,
        endOffset: 5,
        color: .yellow
    )
    let customColor = MarkdownHighlightColor.rgba(
        light: (red: 1.0, green: 0.9, blue: 0.2, alpha: 0.4),
        dark: (red: 0.8, green: 0.7, blue: 0.1, alpha: 0.5)
    )
    _ = MarkdownTextHighlight(startOffset: 6, endOffset: 12, color: customColor)
    _ = MarkdownSelectionActions.none
    _ = MarkdownActionHandlers.default

    // Both StreamMarkdownView initializers.
    let stringView = StreamMarkdownView(
        "# Hello",
        isStreaming: true,
        anchorID: "anchor-1",
        highlights: [highlight],
        selectionActions: actions
    )
    let buffer = StreamingMarkdownBuffer()
    let bufferView = StreamMarkdownView(
        buffer: buffer,
        anchorID: "anchor-2",
        highlights: [highlight],
        selectionActions: .none
    )

    // All public view modifiers.
    let modified = stringView
        .markdownTheme(customTheme)
        .markdownShowsCodeLineNumbers(true)
        .markdownDefersCodeHighlightUpgrade(false)
        .markdownEnablesLatexCopyPopover(true)
        .markdownLinkifiesBareURLs(true)
        .markdownRichStreamingCharacterLimit(120_000)
        .markdownActionHandlers(handlers)
        .markdownMermaidRenderer(nil)
        .markdownMermaidRenderingEnabled(true)
    _ = modified
    _ = bufferView
    _ = defaultTheme

    // Mermaid renderer registration surface.
    StreamMarkdownMermaid.install()
    let webViewRenderer = MermaidBlockRenderer.webView
    _ = webViewRenderer
    _ = MarkdownMermaidRegistry.defaultRenderer

    // Runtime and diagnostics surface.
    StreamMarkdownRuntime.installMemoryPressureHandler()
    StreamMarkdownRuntime.purgeCaches()
    MarkdownRenderMetrics.diagnosticHandler = { _ in }
    MarkdownRenderMetrics.reset()
    MarkdownRenderMetrics.diagnosticHandler = nil

    _ = TestHost(frame: .zero)
}

@MainActor
func exerciseRuntimeBehavior() async throws {
    // Streaming buffer lifecycle.
    let buffer = StreamingMarkdownBuffer(isStreaming: true, flushInterval: .zero)
    buffer.append("# Hello\n\nInline $E = mc^2$\n\n$$\n\\frac{a}{b}\n$$\n")
    guard !buffer.text.isEmpty else {
        throw SmokeError("buffer.text must be non-empty after append")
    }
    await buffer.finishSmoothly(theme: .default)
    guard !buffer.isStreaming else {
        throw SmokeError("buffer.isStreaming must be false after finishSmoothly")
    }

    // A full render through the process-wide cache: heading, inline math,
    // display math, a Swift code block (syntax highlighting), and a mermaid
    // block. This exercises bundled math fonts and the highlight engine in
    // an external consumer binary.
    let markdown = """
    # Render Me

    Inline math $E = mc^2$ inside a paragraph.

    $$
    x^2 + y^2 = z^2
    $$

    ```swift
    let answer = 42
    print(answer)
    ```

    ```mermaid
    graph TD; A-->B
    ```
    """
    let key = MarkdownRenderCache.Key(
        markdownText: markdown,
        isStreaming: false,
        renderPlainText: false,
        themeIdentity: MarkdownTheme.default.cacheIdentity
    )
    _ = MarkdownRenderCache.compute(key: key, theme: .default)

    // Mermaid registration and view construction.
    StreamMarkdownMermaid.install()
    guard MarkdownMermaidRegistry.defaultRenderer != nil else {
        throw SmokeError("MarkdownMermaidRegistry.defaultRenderer must be set after install()")
    }
    let mermaidView = MermaidBlockView(source: "graph TD; A-->B")
    _ = mermaidView
}

struct SmokeError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) {
        self.description = description
    }
}

@main
struct ConsumerSmokeApp {
    @MainActor
    static func main() async {
        do {
            exerciseCompileTimePublicAPIs()
            try await exerciseRuntimeBehavior()
            print("Consumer smoke test passed.")
        } catch {
            print("Consumer smoke test FAILED: \(error)")
            exit(1)
        }
    }
}
EOF

echo "Building external consumer package against $REPO_ROOT ..."
swift build --package-path "$TMP_DIR"

echo "Running consumer smoke binary ..."
swift run --package-path "$TMP_DIR" ConsumerSmoke
