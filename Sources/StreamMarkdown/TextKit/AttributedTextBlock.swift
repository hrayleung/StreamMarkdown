import StreamMarkdownCore
import AppKit
import SwiftUI

/// `NSViewRepresentable` wrapping `MarkdownTextView`. When given a
/// `SelectionAggregator` + `blockID`, the underlying NSTextView reports its
/// selection through the aggregator for quote/highlight UX.
struct AttributedTextBlock: NSViewRepresentable {
    let attributedString: NSAttributedString
    let links: [LinkRange]
    let blockID: UUID?
    let aggregator: SelectionAggregator?
    let contentSignature: UInt64?
    let forwardsVerticalWheelToOuterScrollView: Bool
    @Environment(\.markdownActionHandlers) private var actionHandlers
    @Environment(\.markdownEnablesLatexCopyPopover) private var enablesLatexCopyPopover

    init(
        attributedString: NSAttributedString,
        links: [LinkRange] = [],
        blockID: UUID? = nil,
        aggregator: SelectionAggregator? = nil,
        contentSignature: UInt64? = nil,
        forwardsVerticalWheelToOuterScrollView: Bool = false
    ) {
        self.attributedString = attributedString
        self.links = links
        self.blockID = blockID
        self.aggregator = aggregator
        self.contentSignature = contentSignature
        self.forwardsVerticalWheelToOuterScrollView = forwardsVerticalWheelToOuterScrollView
    }

    func makeCoordinator() -> Coordinator { Coordinator(links: links, actionHandlers: actionHandlers) }

    func makeNSView(context: Context) -> MarkdownTextView {
        let view = MarkdownTextView()
        context.coordinator.actionHandlers = actionHandlers
        view.delegate = context.coordinator
        view.actionHandlers = actionHandlers
        view.enablesLatexCopyPopover = enablesLatexCopyPopover
        view.forwardsVerticalWheelToOuterScrollView = forwardsVerticalWheelToOuterScrollView
        view.aggregator = aggregator
        view.blockID = blockID
        applyAttributedString(to: view, coordinator: context.coordinator)
        registerWithAggregator(view: view)
        return view
    }

    func updateNSView(_ nsView: MarkdownTextView, context: Context) {
        context.coordinator.links = links
        context.coordinator.actionHandlers = actionHandlers
        nsView.actionHandlers = actionHandlers
        nsView.enablesLatexCopyPopover = enablesLatexCopyPopover
        nsView.forwardsVerticalWheelToOuterScrollView = forwardsVerticalWheelToOuterScrollView
        let aggregatorChanged = nsView.aggregator !== aggregator
        let blockChanged = nsView.blockID != blockID
        nsView.aggregator = aggregator
        nsView.blockID = blockID
        if needsAttributedStringApply(nsView, coordinator: context.coordinator) {
            applyAttributedString(to: nsView, coordinator: context.coordinator)
            registerWithAggregator(view: nsView)
        } else if aggregatorChanged || blockChanged {
            registerWithAggregator(view: nsView)
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: MarkdownTextView,
        context: Context
    ) -> CGSize? {
        // NOTHING here may mutate the live view. `sizeThatFits` is a
        // layout-time callback: SwiftUI runs it from inside AppKit's
        // layout/constraint cycle, where this view's own layout manager can
        // already be mid-typesetting. Writing into `textStorage` there is the
        // documented way to corrupt TextKit's bookkeeping — reproduced
        // standalone: a storage edit during `ensureLayout` raises
        // "Range or index out of bounds" from the typesetter, which in the app
        // escaped as the uncaught `-[NSRLEArray objectAtRunIndex:length:]`
        // crash (2026-08-09, twice, both during streaming — the case where an
        // apply is pending on nearly every layout pass). The apply belongs to
        // `updateNSView`; a pending string is MEASURED instead, on a TextKit
        // stack nobody renders from.
        //
        // Two layout phases:
        //
        //  1. SwiftUI ideal-size pass with `proposal.width == nil` — return
        //     `nil` so SwiftUI treats us as flexible-width (matching the
        //     behaviour of `SwiftUI.Text`). Returning a concrete
        //     "unconstrained natural width" here (`naturalWidth(maxWidth:
        //     10_000)`) is the bug that caused blockquote prose to render
        //     past the bubble's right edge: SwiftUI honoured the reported
        //     1000+pt width as the row's ideal and laid out at that
        //     unwrapped width even when the parent column was 700pt wide.
        //  2. SwiftUI definite-width pass with `proposal.width == W` — lay
        //     out at W and report the resulting wrapped height. The text
        //     container's `widthTracksTextView = true` keeps the
        //     NSTextView's wrap point in sync once SwiftUI sets our frame.
        guard let proposedWidth = proposal.width, proposedWidth.isFinite, proposedWidth > 0 else {
            return nil
        }

        let height: CGFloat
        if needsAttributedStringApply(nsView, coordinator: context.coordinator) {
            // The view still holds the previous content; measuring it would
            // report the wrong height for one pass (a clipped or gapped row
            // until the next update). Measure what is ABOUT to be applied.
            let inset = nsView.textContainerInset
            height = MarkdownTextMeasurementStack.height(
                of: MarkdownTextView.scrubbingBareObjectReplacementCharacters(in: attributedString),
                token: MarkdownTextMeasurementStack.Token(
                    key: measurementKey,
                    version: UInt64(attributedString.length)
                ),
                containerWidth: max(1, proposedWidth - inset.width * 2)
            ) + inset.height * 2
        } else {
            height = nsView.computeHeight(forWidth: proposedWidth)
        }
        return CGSize(width: max(1, proposedWidth), height: max(1, height))
    }

    /// Identity of `attributedString` for the shared measuring stack. The
    /// render pipeline's own content signature when there is one; otherwise a
    /// string hash, which only ever costs an extra copy on a collision.
    private var measurementKey: String {
        if let contentSignature { return "sig:\(contentSignature)" }
        return "hash:\(attributedString.string.hashValue)"
    }

    @MainActor
    private func registerWithAggregator(view: MarkdownTextView) {
        guard let aggregator, let blockID else { return }
        aggregator.register(blockID: blockID, textView: view)
    }

    private func needsAttributedStringApply(_ view: MarkdownTextView, coordinator: Coordinator) -> Bool {
        if let contentSignature {
            return coordinator.lastAppliedContentSignature != contentSignature
        }
        return !view.hasAppliedSource(attributedString)
    }

    private func applyAttributedString(to view: MarkdownTextView, coordinator: Coordinator) {
        // Incremental-preferring apply: a growing streaming tail appends in
        // place (TextKit relayouts only the dirtied tail, selection
        // survives); anything else falls back to a full scrubbed
        // setAttributedString. Both paths scrub U+FFFC — a bare one in LLM
        // text makes TextKit add a subview mid-`drawRect:` and crash.
        //
        // The signature is recorded BEFORE the apply, not after: writing the
        // storage synchronously re-enters `updateNSView` (the layout manager's
        // post-edit `setSelectedRange:` posts an accessibility notification and
        // AppKit services it inline, which re-runs SwiftUI's view graph). A
        // coordinator that still said "not applied" there started a second,
        // nested storage edit inside the first one's notification fan-out —
        // half of the build-658 crash. When the view defers an apply for the
        // same reason it replays it once the outer edit unwinds, so claiming
        // it here loses nothing.
        coordinator.lastAppliedContentSignature = contentSignature
        view.applyAttributedStringPreferringIncremental(attributedString)
        view.invalidateHeightCache()
        view.invalidateIntrinsicContentSize()
        // Covers the rare content-changed-but-same-size case the layer's
        // `.duringViewResize` policy wouldn't catch (e.g. a same-height text
        // swap), so the CALayer doesn't keep the previous content's raster.
        view.needsDisplay = true
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var links: [LinkRange]
        var actionHandlers = MarkdownActionHandlers.default
        var lastAppliedContentSignature: UInt64?

        init(links: [LinkRange], actionHandlers: MarkdownActionHandlers) {
            self.links = links
            self.actionHandlers = actionHandlers
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            if let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:)) {
                if let onOpenURL = actionHandlers.onOpenURL, onOpenURL(url) {
                    return true
                }
                NSWorkspace.shared.open(url)
                return true
            }
            return false
        }
    }
}
