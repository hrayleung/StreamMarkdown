import StreamMarkdownCore
import Markdown
import SwiftUI

/// Native SwiftUI/AppKit Markdown renderer.
///
/// Hot-path strategy:
/// 1. Try the process-wide LRU synchronously (free).
/// 2. If miss, render a one-shot plain-text placeholder synchronously and
///    ask the retained coordinator for an off-main parse — promotes once ready.
/// 3. `SelectionAggregator` lives in `@StateObject` so it survives body
///    re-evaluations (no churn).
public struct StreamMarkdownView: View {
    private enum Source {
        case value(String, isStreaming: Bool)
        case buffer(StreamingMarkdownBuffer)
    }

    private let source: Source
    private let explicitTheme: MarkdownTheme?
    private let renderPlainText: Bool
    private let selectionAnchorID: String?
    private let highlights: [MarkdownTextHighlight]
    private let selectionActions: MarkdownSelectionActions

    public init(
        _ markdown: String,
        isStreaming: Bool = false,
        renderPlainText: Bool = false,
        theme: MarkdownTheme? = nil,
        anchorID: String? = nil,
        highlights: [MarkdownTextHighlight] = [],
        selectionActions: MarkdownSelectionActions = .none
    ) {
        self.source = .value(markdown, isStreaming: isStreaming)
        self.renderPlainText = renderPlainText
        self.explicitTheme = theme
        self.selectionAnchorID = anchorID
        self.highlights = highlights
        self.selectionActions = selectionActions
    }

    public init(
        buffer: StreamingMarkdownBuffer,
        renderPlainText: Bool = false,
        theme: MarkdownTheme? = nil,
        anchorID: String? = nil,
        highlights: [MarkdownTextHighlight] = [],
        selectionActions: MarkdownSelectionActions = .none
    ) {
        self.source = .buffer(buffer)
        self.renderPlainText = renderPlainText
        self.explicitTheme = theme
        self.selectionAnchorID = anchorID
        self.highlights = highlights
        self.selectionActions = selectionActions
    }

    public var body: some View {
        switch source {
        case .value(let markdown, let isStreaming):
            StreamMarkdownRendererView(
                markdownText: markdown,
                isStreaming: isStreaming,
                textChunks: nil,
                explicitTheme: explicitTheme,
                renderPlainText: renderPlainText,
                selectionAnchorID: selectionAnchorID,
                highlights: highlights,
                selectionActions: selectionActions
            )
        case .buffer(let buffer):
            BufferStreamMarkdownView(
                buffer: buffer,
                explicitTheme: explicitTheme,
                renderPlainText: renderPlainText,
                selectionAnchorID: selectionAnchorID,
                highlights: highlights,
                selectionActions: selectionActions
            )
        }
    }
}

private struct BufferStreamMarkdownView: View {
    @ObservedObject var buffer: StreamingMarkdownBuffer
    let explicitTheme: MarkdownTheme?
    let renderPlainText: Bool
    let selectionAnchorID: String?
    let highlights: [MarkdownTextHighlight]
    let selectionActions: MarkdownSelectionActions

    var body: some View {
        StreamMarkdownRendererView(
            markdownText: buffer.text,
            isStreaming: buffer.isStreaming,
            textChunks: buffer.textChunks,
            explicitTheme: explicitTheme,
            renderPlainText: renderPlainText,
            selectionAnchorID: selectionAnchorID,
            highlights: highlights,
            selectionActions: selectionActions
        )
    }
}

private struct StreamMarkdownRendererView: View {
    let markdownText: String
    let isStreaming: Bool
    let textChunks: [String]?
    let explicitTheme: MarkdownTheme?
    let renderPlainText: Bool
    let selectionAnchorID: String?
    let highlights: [MarkdownTextHighlight]
    let selectionActions: MarkdownSelectionActions

    @Environment(\.markdownTheme) private var environmentTheme
    @Environment(\.markdownRichStreamingCharacterLimit) private var richStreamingCharacterLimit
    @Environment(\.markdownLinkifiesBareURLs) private var linkifiesBareURLs
    @Environment(\.markdownActionHandlers) private var actionHandlers

    @StateObject private var aggregatorStore = SelectionAggregatorStore()
    @StateObject private var renderCoordinator = MarkdownRenderCoordinator()

    var body: some View {
        let theme = explicitTheme ?? environmentTheme
        let key = MarkdownRenderCache.Key(
            markdownText: markdownText,
            isStreaming: isStreaming,
            renderPlainText: renderPlainText,
            linkifiesBareURLs: linkifiesBareURLs,
            themeIdentity: theme.cacheIdentity
        )

        // Synchronous LRU hit — free, common case after first parse.
        let syncHit = MarkdownRenderCache.tryGet(key: key)
        // The retained async parse is reused only when it belongs to the
        // current content lineage:
        //  - same key (non-streaming first open: the async parse populates
        //    the coordinator output before the next body-level cache lookup,
        //    so that retained output is the source of truth in the window);
        //  - the current text is a growth of the parsed text under the same
        //    fonts/mode (streaming flushes mint a fresh key each ~100 ms, and
        //    the streaming→persisted swap reuses the final streaming parse —
        //    showing the last parse instead of flickering to the placeholder).
        // A recycled cell that kept this view's `@State` for a DIFFERENT
        // message fails the lineage test and falls back to the placeholder
        // rather than briefly rendering the previous row's content.
        let retained = renderCoordinator.output
        let parsed = syncHit ?? (isLineageMatch(current: key, parsed: retained?.key) ? retained?.value : nil)
        let usesPlainStreamingFallback = shouldUsePlainStreamingFallback

        // No implicit animation on placeholder↔parsed swaps. Cross-fades left
        // two text layers (SwiftUI Text + NSTextView) composited for a frame —
        // the "fonts stacked on top of each other" flash while generating.
        return Group {
            if usesPlainStreamingFallback {
                StreamingPlainTextView(text: markdownText, chunks: textChunks, theme: theme)
                    .transition(.identity)
            } else if let parsed {
                renderedBlocks(parsed: parsed, theme: theme)
                    .transition(.identity)
            } else {
                placeholder(theme: theme, markdownText: markdownText)
                    .transition(.identity)
            }
        }
        .transaction { transaction in
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
        .onAppear {
            updateParseRequest(key: key, theme: theme, usesPlainStreamingFallback: usesPlainStreamingFallback)
        }
        .onChange(of: key) { _, newKey in
            updateParseRequest(key: newKey, theme: theme, usesPlainStreamingFallback: usesPlainStreamingFallback)
        }
        .onChange(of: usesPlainStreamingFallback) { _, usesFallback in
            updateParseRequest(key: key, theme: theme, usesPlainStreamingFallback: usesFallback)
        }
        .onReceive(MarkdownRenderCache.insertNotifications) { _ in
            // Heals the placeholder-stuck state from OUTSIDE the view's own
            // lifecycle: targets the leaf view directly, so it works even
            // when the enclosing `.equatable()` gate prunes body re-evals
            // and the parse that produced the value was issued by another
            // view (prewarm, another cell). No-op once we already hold the
            // current key's parse. Streaming keys are never cached, so this
            // only fires for stable keys.
            guard !usesPlainStreamingFallback,
                  renderCoordinator.output?.key != key,
                  let value = MarkdownRenderCache.tryGet(key: key) else { return }
            renderCoordinator.adopt(value, for: key)
        }
    }

    private func updateParseRequest(
        key: MarkdownRenderCache.Key,
        theme: MarkdownTheme,
        usesPlainStreamingFallback: Bool
    ) {
        if usesPlainStreamingFallback {
            renderCoordinator.cancelStreaming()
        } else {
            renderCoordinator.request(key: key, theme: theme)
        }
    }

    /// Whether a retained parse (produced for `parsed`) may stand in for the
    /// `current` key. True when they're the same key, or when `current` is a
    /// growth of `parsed` under identical fonts/mode — i.e. the same message
    /// streaming or finishing, NOT a different message that recycled into this
    /// view's preserved `@State`.
    private func isLineageMatch(
        current: MarkdownRenderCache.Key,
        parsed: MarkdownRenderCache.Key?
    ) -> Bool {
        renderCoordinator.output != nil
            && MarkdownParseLineage.matches(current: current, retained: parsed)
    }

    @ViewBuilder
    private func renderedBlocks(parsed: MarkdownRenderCache.Value, theme: MarkdownTheme) -> some View {
        let anchorContext = MarkdownAnchorContext(
            aggregator: aggregatorStore.aggregator,
            layout: parsed.layout
        )
        let inputs = AggregatorInputs(
            anchorID: selectionAnchorID,
            blocks: parsed.layout.aggregatorBlocks,
            persistedHighlights: highlights
        )
        // Copy/Quote for standalone display-math blocks. Copy is always
        // available; Quote routes the raw LaTeX through the live aggregator
        // (which holds the freshest `onQuote` action), and is offered only when
        // the anchor is quotable — assistant messages pass a real
        // anchorID, user-authored content renders with nil and gets Copy-only.
        let mathActions = MarkdownMathSourceActions(
            copy: { [actionHandlers] source in
                if let onCopyText = actionHandlers.onCopyText {
                    onCopyText(source)
                } else {
                    PasteboardHelper.writeString(source)
                }
            },
            quote: (selectionActions.onQuote != nil && selectionAnchorID != nil)
                ? { [aggregator = aggregatorStore.aggregator] latex in aggregator.quoteRawSource(latex) }
                : nil
        )
        VStack(alignment: .leading, spacing: 0) {
            ForEach(parsed.indexedGroups, id: \.id) { item in
                MarkdownGroupView(group: item.group, path: [item.position])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.markdownTheme, theme)
        .environment(\.markdownAnchor, anchorContext)
        .environment(\.markdownMathSourceActions, mathActions)
        // Update the aggregator only when its inputs actually change. The
        // previous `let _ = aggregatorStore.update(...)` inside body ran on
        // every body re-eval, which in turn re-walked every block's
        // textStorage to re-apply highlights — the dominant per-frame cost
        // in long conversations.
        .onAppear {
            aggregatorStore.update(
                anchorID: inputs.anchorID,
                actions: selectionActions,
                blocks: inputs.blocks,
                persistedHighlights: inputs.persistedHighlights
            )
        }
        .onChange(of: inputs) { _, newInputs in
            aggregatorStore.update(
                anchorID: newInputs.anchorID,
                actions: selectionActions,
                blocks: newInputs.blocks,
                persistedHighlights: newInputs.persistedHighlights
            )
        }
    }

    private var shouldUsePlainStreamingFallback: Bool {
        guard isStreaming, let richStreamingCharacterLimit else { return false }
        return markdownText.count > richStreamingCharacterLimit
    }

    /// Composite key used to gate aggregator re-applies. Closures
    /// (`selectionActions`) are intentionally excluded — they may be
    /// rebuilt on every body call and would defeat the gate; the latest
    /// `selectionActions` is captured from the enclosing struct when the
    /// `.onChange` closure fires, which is good enough for menu intents.
    private struct AggregatorInputs: Equatable {
        let anchorID: String?
        let blocks: [SelectionAggregator.BlockOffsetInfo]
        let persistedHighlights: [MarkdownTextHighlight]
    }

    @ViewBuilder
    private func placeholder(theme: MarkdownTheme, markdownText: String) -> some View {
        // Theme-matched TextKit placeholder (same body font + paragraph style
        // as the eventual prose group). The previous SwiftUI `Text(.body)` used
        // system metrics that disagreed with `theme.bodyFont` / line height —
        // on the first parse promote, glyphs from both stacks painted for a
        // frame and read as overlapping fonts while generating.
        let attributes: [NSAttributedString.Key: Any] = [
            .font: theme.bodyFont,
            .foregroundColor: theme.baseColor,
            .paragraphStyle: theme.bodyParagraphStyle,
        ]
        let attributed = CJKPunctuationSpacing.applied(
            to: NSAttributedString(string: markdownText, attributes: attributes)
        )
        AttributedTextBlock(
            attributedString: attributed,
            contentSignature: placeholderSignature(for: markdownText)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(0.92)
    }

    /// Stable, cheap signature so the placeholder TextKit view reuses storage
    /// across body re-evals of the same growing prefix.
    private func placeholderSignature(for text: String) -> UInt64 {
        var hasher = FNVHasher()
        hasher.combine("md-placeholder")
        // Bound the fingerprint work: full-string hash on every streaming
        // flush of a long reply is wasteful; length + tail is enough.
        hasher.combine("\(text.utf8.count)")
        hasher.combine(String(text.suffix(64)))
        return hasher.value
    }
}

extension MarkdownRenderCache.Value {
    /// Pre-computed `(MarkdownBlockID, MarkdownRenderGroup)` pairs whose
    /// `ForEach` id is `(position, kind)` — NOT the content signature. Keying on
    /// the content signature meant the growing tail prose group got a fresh id
    /// every streaming flush, so SwiftUI tore down and rebuilt its
    /// `NSTextView` (a full TextKit-stack allocation + glyph layout from
    /// scratch) ~10x/sec. With a kind-based id the tail view is reused; the
    /// real `contentSignature` is still threaded down to
    /// `AttributedTextBlock`, which applies the new attributed string in place.
    var indexedGroups: [IndexedGroup] {
        groups.enumerated().map { offset, group in
            IndexedGroup(
                id: MarkdownBlockID(position: offset, signature: group.kindTag),
                position: offset,
                group: group
            )
        }
    }

}

struct IndexedGroup: Identifiable {
    let id: MarkdownBlockID
    let position: Int
    let group: MarkdownRenderGroup
}

/// Decides whether a retained parse may stand in for the current render key
/// (see `StreamMarkdownView`'s coordinator output reuse). Pure key comparison so it
/// can be unit-tested without a view.
enum MarkdownParseLineage {
    /// True when `retained` produced content the `current` key may display:
    /// the same key, or `current` is a growth of `retained` under identical
    /// fonts/mode (the same message streaming or finishing). False for a
    /// different message — the recycled-cell stale-content case.
    static func matches(
        current: MarkdownRenderCache.Key,
        retained: MarkdownRenderCache.Key?
    ) -> Bool {
        guard let retained else { return false }
        if retained == current { return true }
        return current.renderPlainText == retained.renderPlainText
            && current.linkifiesBareURLs == retained.linkifiesBareURLs
            && current.themeIdentity == retained.themeIdentity
            && !retained.markdownText.isEmpty
            && current.markdownText.hasPrefix(retained.markdownText)
    }
}

/// Holder so we don't re-create `SelectionAggregator` on every body call.
@MainActor
final class SelectionAggregatorStore: ObservableObject {
    private(set) var aggregator: SelectionAggregator

    init() {
        self.aggregator = SelectionAggregator(
            anchorID: nil,
            actions: .none,
            blocks: [],
            persistedHighlights: []
        )
    }

    /// Mutates the existing aggregator in place. We deliberately do NOT
    /// publish — the aggregator is referenced by descendant views that
    /// register themselves; mutations propagate through those registrations
    /// rather than via SwiftUI invalidation, which would cause body churn.
    func update(
        anchorID: String?,
        actions: MarkdownSelectionActions,
        blocks: [SelectionAggregator.BlockOffsetInfo],
        persistedHighlights: [MarkdownTextHighlight]
    ) {
        if aggregator.anchorID != anchorID {
            aggregator.reset(
                anchorID: anchorID,
                actions: actions,
                blocks: blocks,
                persistedHighlights: persistedHighlights
            )
            return
        }
        aggregator.actions = actions
        aggregator.update(blocks: blocks, persistedHighlights: persistedHighlights)
    }
}


public extension StreamingMarkdownBuffer {
    func finishSmoothly(
        theme: MarkdownTheme = .default,
        renderPlainText: Bool = false,
        linkifiesBareURLs: Bool = true
    ) async {
        let finalText = textIncludingPending
        if !finalText.isEmpty {
            await MarkdownRenderCache.prepareForImmediateDisplay(
                items: [MarkdownRenderCache.PrewarmItem(
                    markdownText: finalText,
                    renderPlainText: renderPlainText,
                    linkifiesBareURLs: linkifiesBareURLs
                )],
                theme: theme,
                concurrency: 1
            )
        }
        finish()
    }
}
