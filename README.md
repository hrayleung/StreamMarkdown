# StreamMarkdown

[![CI](https://github.com/hrayleung/StreamMarkdown/actions/workflows/ci.yml/badge.svg)](https://github.com/hrayleung/StreamMarkdown/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hrayleung/StreamMarkdown?sort=semver)](https://github.com/hrayleung/StreamMarkdown/releases)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-007AFF)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-green.svg)](LICENSE)

StreamMarkdown is a native macOS Markdown renderer for SwiftUI, built on AppKit and TextKit 1. It is engineered for token-by-token LLM streaming: incomplete emphasis, unclosed code fences, half-typed tables, and mid-stream math are repaired deterministically on every flush, so users see stable, correctly typeset output while tokens are still arriving.

Everything is native — no web view is involved in rendering prose, math, tables, or code. LaTeX math is typeset with Core Text, code blocks are syntax-highlighted natively, and the only optional web view is the isolated Mermaid diagram module, which you can omit entirely.

## Features

- **CommonMark & GFM** — headings, paragraphs, emphasis/strong/strikethrough, links with optional bare-URL linkification, ordered/unordered/task lists, blockquotes, aligned tables, thematic breaks, HTML blocks, and HTML `<br>` line breaks.
- **Streaming-first architecture** — `StreamingMarkdownBuffer` with immediate first-token flush, deterministic content-preserving repair, lineage-aware parse reuse, a process-wide LRU render cache, `finishSmoothly` for flicker-free stream completion, and automatic plaintext fallback for very large in-flight streams.
- **Native LaTeX math** — Core Text typesetting via the bundled `StreamMarkdownMath` module and math fonts; inline `$...$` / `\(...\)` and display `$$...$$` / `\[...\]` / ```` ```math ````; click-to-copy LaTeX source popover.
- **Syntax-highlighted code blocks** — Highlight.js via `HighlighterSwift` for finished blocks, a fast local tokenizer during streaming, optional line numbers, folding, a copy button, and horizontal scrolling with vertical wheel forwarding.
- **Text selection, quoting & highlights** — cross-block selection aggregation, opt-in context-menu Quote/Highlight/Remove actions, persistent anchor-relative UTF-16 highlights.
- **CJK typography polish** — AAT half-width bracket spacing for fullwidth CJK brackets without altering selection offsets or copied text.
- **Optional Mermaid diagrams** — isolated `WKWebView` module behind `MermaidBlockRenderer`; graceful fallback to a syntax-highlighted code block when the renderer is not installed.

## Requirements

- macOS 14.0+ (Sonoma or later)
- Swift 5.9+ / Xcode 15+

## Installation

Add the package with Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/hrayleung/StreamMarkdown.git", from: "1.0.0") // Replace with the latest release version
]
```

Then depend on the products you need:

```swift
.target(
    name: "YourApp",
    dependencies: [
        .product(name: "StreamMarkdown", package: "StreamMarkdown"),
        // Optional additions:
        // .product(name: "StreamMarkdownMermaid", package: "StreamMarkdown"),
        // .product(name: "StreamMarkdownCore", package: "StreamMarkdown"),
    ]
)
```

In Xcode, use **File > Add Package Dependencies...** and enter `https://github.com/hrayleung/StreamMarkdown.git`.

### Products

| Product | Description |
| --- | --- |
| `StreamMarkdown` | The main SwiftUI/AppKit renderer. Re-exports `StreamMarkdownCore` and bundles the internal `StreamMarkdownMath` typesetter. Depend on this for normal use. |
| `StreamMarkdownCore` | UI-free streaming buffer and Markdown preparation pipeline for macOS 14+; depends on `swift-markdown`. Useful for testing streaming logic in isolation. |
| `StreamMarkdownMermaid` | Optional `WKWebView`-backed Mermaid diagram renderer. Omit it and Mermaid blocks degrade to highlighted code blocks. |

## Quick Start

### Static Markdown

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

### Streaming Markdown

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
        await buffer.finishSmoothly(theme: .default)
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

> **Tip:** pass the same `theme`, `renderPlainText`, and `linkifiesBareURLs` values to `finishSmoothly` as the view uses, so the prewarmed final render lands as a synchronous cache hit and the end of streaming is visually seamless.

## View Modifiers Reference

| Modifier | Parameter | Default | Behavior |
| --- | --- | --- | --- |
| `.markdownTheme(_:)` | `MarkdownTheme` | `.default` | Applies a full typography/color/geometry theme. Changing it invalidates cached renders automatically. |
| `.markdownShowsCodeLineNumbers(_:)` | `Bool` | `false` | Shows gutter line numbers in code blocks. |
| `.markdownDefersCodeHighlightUpgrade(_:)` | `Bool` | `false` | Keeps code blocks on the fast local tokenizer (at `.utility` priority) until toggled back to `false`, deferring the full Highlight.js upgrade pass. |
| `.markdownEnablesLatexCopyPopover(_:)` | `Bool` | `true` | Enables the click-to-copy LaTeX source popover on math. |
| `.markdownLinkifiesBareURLs(_:)` | `Bool` | `true` | Turns bare URLs in prose into clickable links. |
| `.markdownRichStreamingCharacterLimit(_:)` | `Int?` | `nil` | While streaming, documents longer than the limit render as lightweight plaintext. The final non-streaming render is always rich Markdown. |
| `.markdownActionHandlers(_:)` | `MarkdownActionHandlers` | `.default` | Routes link activation and copy events through application handlers. |
| `.markdownMermaidRenderer(_:)` | `MermaidBlockRenderer?` | unset (uses registry default) | Overrides the Mermaid renderer for this view hierarchy; passing `nil` explicitly disables Mermaid rendering for that subtree even if a global default is installed. |
| `.markdownMermaidRenderingEnabled(_:)` (`StreamMarkdownMermaid`) | `Bool` | `true` (arg default) | Convenience modifier in `StreamMarkdownMermaid` that sets `.webView` (`true`) or disables Mermaid (`false`) for the view hierarchy. |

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

For complete control, construct `MarkdownTheme` directly — fonts, colors, corner radii, line-height multiples, paragraph spacing, per-level heading size multipliers, and syntax styling are all configurable. Code highlighting is customized through `MarkdownSyntaxTheme` (light/dark Highlight.js theme names) and `MarkdownSyntaxPalette` (per-token-type colors).

Every theme carries a precomputed `cacheIdentity`; changing typography, colors, geometry, heading scale, or syntax styling automatically invalidates cached parses and layouts.

## Prewarming & Memory Management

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

Cache ceilings are bounded: the parse/layout LRU holds up to 256 entries within an estimated ~32 MB budget, and the syntax-highlight cache holds up to 192 entries within an ~8 MB budget.

## Selection, Quoting & Highlights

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

`MarkdownSelectionSnapshot` carries the selected text, surrounding prefix/suffix context, anchor-relative UTF-16 offsets, and any overlapping highlight IDs. Highlights persist across re-renders as anchor-relative UTF-16 ranges:

```swift
let highlight = MarkdownTextHighlight(
    startOffset: 0,
    endOffset: 24,
    color: .yellow
)

let custom = MarkdownHighlightColor.rgba(
    light: (red: 1.0, green: 0.9, blue: 0.2, alpha: 0.4),
    dark: (red: 0.8, green: 0.7, blue: 0.1, alpha: 0.5)
)
```

`anchorID` is required for selections, quotes, and highlights to be anchored to a stable document identity — pass one whenever you use these features.

## Links, Copy & Scroll Integration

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

Horizontally scrollable code blocks forward vertical-dominant wheel gestures to the enclosing scroll view. A plain outer `NSScrollView` works automatically. If several nested scroll views exist, mark the intended vertical host:

```swift
final class TimelineScrollView: NSScrollView, MarkdownVerticalScrollHost {}
```

`MarkdownVerticalScrollHost` is only a marker protocol; it requires no additional implementation.

## Mermaid Diagrams

Mermaid support is optional and isolated in the `StreamMarkdownMermaid` module. Install the process-wide default renderer once:

```swift
import StreamMarkdownMermaid

StreamMarkdownMermaid.install()
```

or scope it to a view hierarchy:

```swift
StreamMarkdownView(markdown)
    .markdownMermaidRenderingEnabled()
```

Web-view prewarming can be requested explicitly via `MarkdownMermaidRegistry.requestPrewarmIfConfigured()` — it is a no-op unless a renderer is installed. You can also supply a custom renderer through `MermaidBlockRenderer` and `.markdownMermaidRenderer(_:)`.

Without a registered renderer, a `mermaid` fenced code block gracefully falls back to an ordinary syntax-highlighted code block, so omitting the module never breaks rendering.

## Diagnostics

`MarkdownRenderMetrics` exposes renderer counters and an optional diagnostic event handler:

```swift
MarkdownRenderMetrics.diagnosticHandler = { event in
    logger.debug("\(event.name) \(event.fields)")
}

print(MarkdownRenderMetrics.liveTextViewCount)        // live TextKit views
print(MarkdownRenderMetrics.shadowLayoutCount)        // shadow layout managers
print(MarkdownRenderMetrics.liveMeasureLayoutCount)   // measurement layouts
print(MarkdownRenderMetrics.midEditMeasurementCount)  // measurements during edits
```

Use `MarkdownRenderMetrics.reset()` in tests before measuring layout activity.

## Architecture & Streaming Design

The package is split into four modules:

- **`StreamMarkdownCore`** — UI-free streaming buffer and Markdown preparation pipeline for macOS 14+. Built on Foundation, Combine, `os`, and `swift-markdown`, it repairs common streaming artifacts, protects inline code, recognizes display and inline math, normalizes block spacing, and prepares input for parsing.
- **`StreamMarkdownMath`** — internal Core Text math typesetting engine with bundled math fonts.
- **`StreamMarkdown`** — the native renderer: AST walking, block grouping, layout caching, TextKit views, selection and highlights, syntax highlighting, code/table/quote/HTML blocks, and the public SwiftUI API.
- **`StreamMarkdownMermaid`** — optional `WKWebView`-backed Mermaid diagrams, isolated behind a renderer registry so applications that do not need diagrams never pay for a web view.

### Why streaming stays smooth

Streaming Markdown is difficult because every token can change the document structure. StreamMarkdown is built around a few deliberate guarantees:

1. `StreamingMarkdownBuffer` coalesces token deltas on the main actor while flushing the first visible token immediately.
2. Repairs are deterministic and content-preserving, so streaming prefixes can be completed without dropping user-visible text.
3. `MarkdownRenderCache` keys complete parse/layout values by content fingerprint, streaming state, plaintext mode, bare-link mode, and theme identity.
4. Reused rows can adopt a compatible retained parse instead of flashing a placeholder.
5. Cache insertion notifications let visible rows heal when background prewarming completes.
6. TextKit measurement uses theme-matched containers, shadow layout managers, and an isolated measurement stack while an edit is in flight.
7. View identity is stable and content transitions are identity transitions, avoiding flicker, height oscillation, and animation churn during token flushes.
8. `finishSmoothly(theme:)` precomputes the final stable render before ending streaming, so the final row lands as a synchronous cache hit.

## Development & Releasing

Local development:

```bash
swift build                 # Debug build
swift build -c release      # Release build
swift test                  # Run the full test suite
./.github/scripts/consumer-smoke-test.sh   # External consumer integration test
```

CI runs on every push and pull request to `main`: a macOS 15 / macOS 26 matrix performing debug and release builds plus the XCTest suite, an `xcodebuild` package-scheme build, and an external consumer smoke test that compiles and runs a throwaway package against all three library products without `@testable`.

### Releasing

Releases are automated by the **Release** workflow. Two equivalent methods:

1. **Push a SemVer tag** (bare SemVer recommended; `v`-prefixed tags are also supported):

   ```bash
   git tag -a 0.1.0 -m "0.1.0"
   git push origin 0.1.0
   ```

2. **Dispatch the workflow manually** from GitHub Actions, supplying the version (e.g. `0.1.0` or `1.0.0-rc.1`). Enable `dry_run` to exercise the full validation and verification pipeline without creating a tag or release; enable `prerelease` (or use a SemVer pre-release suffix) to publish a pre-release.

The workflow validates strict SemVer, rejects duplicate or ambiguous tags (`1.0.0` vs `v1.0.0`), requires stable releases to be rooted on `main`, runs the full test suite, release build, `xcodebuild` build, and consumer smoke test on both macOS versions, then creates a GitHub Release with auto-generated notes grouped by label categories.

## License

StreamMarkdown is available under the Apache License 2.0. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
