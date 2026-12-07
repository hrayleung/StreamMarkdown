# StreamMarkdown

StreamMarkdown is a native macOS SwiftUI package for rendering Markdown as it arrives. It combines incremental streaming input, a deterministic Markdown preparation pipeline, a parse/layout cache, TextKit 1 measurement, native inline and display math, syntax-highlighted code blocks, selectable text, highlights, and optional Mermaid diagrams.

The renderer is native AppKit/SwiftUI. It does not use a web view for ordinary Markdown, math, or code rendering.

## Architecture

The package is split into four modules:

- **StreamMarkdownCore** — Foundation-only streaming buffer and Markdown preparation pipeline. It repairs common streaming artifacts, protects inline code, recognizes display and inline math, normalizes block spacing, and prepares input for `swift-markdown`.
- **StreamMarkdownMath** — Core Text math typesetting and bundled math fonts.
- **StreamMarkdown** — the native renderer: AST walking, block grouping, layout caching, TextKit views, selection and highlights, syntax highlighting, code/table/quote/HTML blocks, and the public SwiftUI API.
- **StreamMarkdownMermaid** — optional `WKWebView`-backed Mermaid diagrams. Mermaid is isolated behind a renderer registry, so applications that do not need diagrams do not pay for a web view.

## Why streaming stays smooth

Streaming Markdown is difficult because every token can change the document structure. StreamMarkdown is built around a few deliberate guarantees:

1. `StreamingMarkdownBuffer` coalesces token deltas on the main actor while flushing the first visible token immediately.
2. Repairs are deterministic and content-preserving, so streaming prefixes can be completed without dropping user-visible text.
3. `MarkdownRenderCache` keys complete parse/layout values by content fingerprint, streaming state, plaintext mode, bare-link mode, and theme identity.
4. Reused rows can adopt a compatible retained parse instead of flashing a placeholder.
5. Cache insertion notifications let visible rows heal when background prewarming completes.
6. TextKit measurement uses theme-matched containers, shadow layout managers, and an isolated measurement stack when an edit is in flight.
7. View identity is stable and content transitions are identity transitions, avoiding clouding, height oscillation, and animation churn during token flush.
8. `finishSmoothly(theme:)` precomputes the final stable render before ending streaming, so the final row usually lands as a synchronous cache hit.

## Installation

Add the package with Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/your-org/StreamMarkdown.git", from: "1.0.0")
]
```

Then depend on the products you need:

```swift
.target(
    name: "YourApp",
    dependencies: [
        .product(name: "StreamMarkdown", package: "StreamMarkdown")
    ]
)
```

For Mermaid support, also add:

```swift
.product(name: "StreamMarkdownMermaid", package: "StreamMarkdown")
```

The minimum deployment target is macOS 14.

## Quick start: static Markdown

```swift
import SwiftUI
import StreamMarkdown

struct AnswerView: View {
    let markdown: String

    var body: some View {
        StreamMarkdownView(markdown)
            .markdownTheme(.default)
    }
}
```

The string-based initializer is value-driven: changing the string or streaming flag updates the rendered content without requiring a view-model object.

## Quick start: streaming Markdown

```swift
import SwiftUI
import StreamMarkdown

@MainActor
final class AnswerModel: ObservableObject {
    let buffer = StreamingMarkdownBuffer(
        isStreaming: true,
        flushInterval: .milliseconds(50),
        maxChunkSize: 2048
    )

    func appendToken(_ token: String) {
        buffer.append(token)
    }

    func complete() async {
        await buffer.finishSmoothly()
    }
}

struct StreamingAnswerView: View {
    @ObservedObject var model: AnswerModel

    var body: some View {
        StreamMarkdownView(buffer: model.buffer)
    }
}
```

The first token is committed synchronously so a new answer does not wait for a timer. Later deltas coalesce at `flushInterval`. Use `flushNow()` when a UI boundary requires immediate visibility, `finish()` when the stream ends, and `reset(isStreaming:)` before reusing the buffer.

## Theming

`MarkdownTheme.default` uses platform text styles plus adaptive light/dark colors. Use `MarkdownTheme.system` for common customization:

```swift
let theme = MarkdownTheme.system(
    bodySize: 15,
    bodyFontFamily: "New York",
    codeFontFamily: "SF Mono",
    codeSizeMultiplier: 0.88
)

StreamMarkdownView(markdown)
    .markdownTheme(theme)
```

For complete control, construct `MarkdownTheme` directly. Themes carry a precomputed `cacheIdentity`; changing typography, colors, geometry, heading scale, or syntax styling invalidates cached parses automatically.

Additional view modifiers include:

```swift
StreamMarkdownView(markdown)
    .markdownShowsCodeLineNumbers(true)
    .markdownDefersCodeHighlightUpgrade(true)
    .markdownEnablesLatexCopyPopover(true)
    .markdownLinkifiesBareURLs(true)
    .markdownRichStreamingCharacterLimit(120_000)
```

`markdownRichStreamingCharacterLimit` falls back to lightweight plaintext while very large streams are still arriving. The final non-streaming render remains rich Markdown.

## Prewarming and memory pressure

Precompute likely-visible content before rows appear:

```swift
let items = messages.map {
    MarkdownRenderCache.PrewarmItem(
        markdownText: $0.text,
        renderPlainText: false,
        linkifiesBareURLs: true
    )
}

let prewarmTask = MarkdownRenderCache.prewarm(
    items: items,
    theme: .default,
    concurrency: 2
)
```

For a final streaming render that is about to become stable:

```swift
await MarkdownRenderCache.prepareForImmediateDisplay(
    items: [MarkdownRenderCache.PrewarmItem(markdownText: finalText, renderPlainText: false)],
    theme: .default,
    concurrency: 1
)
```

Install the memory-pressure handler once during app startup:

```swift
StreamMarkdownRuntime.installMemoryPressureHandler()
```

This purges syntax-highlight caches on memory warnings and parse caches under critical pressure. Applications with their own resource-pressure policy can purge both cache families explicitly with `StreamMarkdownRuntime.purgeCaches()`.

## Selection, quoting, and highlights

Selection actions are opt-in. Supplying a callback enables the matching context-menu item; omitting it hides that item.

```swift
let actions = MarkdownSelectionActions(
    onQuote: { snapshot in
        print(snapshot.selectedText)
    },
    onHighlight: { snapshot in
        print(snapshot.startOffset, snapshot.endOffset)
    },
    onRemoveHighlights: { ids in
        print(ids)
    }
)

StreamMarkdownView(
    markdown,
    anchorID: messageID.uuidString,
    highlights: highlights,
    selectionActions: actions
)
```

Highlights use anchor-relative UTF-16 offsets:

```swift
let highlight = MarkdownTextHighlight(
    startOffset: 0,
    endOffset: 24,
    color: .yellow
)
```

## Link, copy, and wheel-scroll integration

Use `MarkdownActionHandlers` to route links and copied text through application services:

```swift
let handlers = MarkdownActionHandlers(
    onOpenURL: { url in
        // Return true when the application handled the URL.
        openInAppBrowser(url)
        return true
    },
    onCopyText: { text in
        copyThroughApplicationPasteboardService(text)
    }
)

StreamMarkdownView(markdown)
    .markdownActionHandlers(handlers)
```

Horizontally scrollable code blocks forward vertical-dominant wheel gestures to an enclosing scroll view. A plain outer `NSScrollView` works automatically. If several nested scroll views exist, mark the intended vertical host:

```swift
final class TimelineScrollView: NSScrollView, MarkdownVerticalScrollHost {}
```

`MarkdownVerticalScrollHost` is only a marker protocol; it does not require additional implementation.

## Mermaid diagrams

Mermaid support is optional. Install the process-wide default renderer once:

```swift
import StreamMarkdownMermaid

StreamMarkdownMermaid.install()
```

or scope it to a view hierarchy:

```swift
StreamMarkdownView(markdown)
    .markdownMermaidRenderingEnabled()
```

Without a registered Mermaid renderer, a `mermaid` fenced code block gracefully falls back to an ordinary syntax-highlighted code block.

You can provide a custom renderer through `MermaidBlockRenderer` and `.markdownMermaidRenderer(_:)`.

## Diagnostics

`MarkdownRenderMetrics` exposes renderer counters and an optional diagnostic event handler:

```swift
MarkdownRenderMetrics.diagnosticHandler = { event in
    logger.debug("\(event.name) \(event.fields)")
}
```

Use `MarkdownRenderMetrics.reset()` in tests before measuring layout activity.

## License

StreamMarkdown is available under the Apache License 2.0. See `LICENSE` and `THIRD_PARTY_NOTICES.md`.
