import StreamMarkdownCore
import SwiftUI

/// Environment value carrying the per-anchor selection coordinator and the
/// pre-walked layout used to look up per-block offsets.
struct MarkdownAnchorContext {
    let aggregator: SelectionAggregator
    let layout: MarkdownAnchorLayout
}

private struct MarkdownAnchorContextKey: EnvironmentKey {
    static let defaultValue: MarkdownAnchorContext? = nil
}

extension EnvironmentValues {
    var markdownAnchor: MarkdownAnchorContext? {
        get { self[MarkdownAnchorContextKey.self] }
        set { self[MarkdownAnchorContextKey.self] = newValue }
    }
}
