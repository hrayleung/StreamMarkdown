import AppKit
import os
import SwiftUI

@MainActor
public protocol MarkdownVerticalScrollHost: NSScrollView {}

public struct MermaidBlockRenderer: Sendable {
    public let prewarm: @Sendable () -> Void
    public let makeView: @MainActor @Sendable (String) -> AnyView

    public init(prewarm: @escaping @Sendable () -> Void, makeView: @escaping @MainActor @Sendable (String) -> AnyView) {
        self.prewarm = prewarm
        self.makeView = makeView
    }
}

public enum MarkdownMermaidRegistry {
    private static let storage = OSAllocatedUnfairLock<MermaidBlockRenderer?>(initialState: nil)

    public static var defaultRenderer: MermaidBlockRenderer? {
        get { storage.withLock { $0 } }
        set { storage.withLock { $0 = newValue } }
    }

    public static func requestPrewarmIfConfigured() {
        defaultRenderer?.prewarm()
    }
}

public struct MarkdownActionHandlers: Sendable {
    public var onOpenURL: (@MainActor @Sendable (URL) -> Bool)?
    public var onCopyText: (@MainActor @Sendable (String) -> Void)?

    public init(
        onOpenURL: (@MainActor @Sendable (URL) -> Bool)? = nil,
        onCopyText: (@MainActor @Sendable (String) -> Void)? = nil
    ) {
        self.onOpenURL = onOpenURL
        self.onCopyText = onCopyText
    }

    public static let `default` = MarkdownActionHandlers()
}

private struct MarkdownShowsCodeLineNumbersKey: EnvironmentKey { static let defaultValue = false }
private struct MarkdownDefersCodeHighlightUpgradeKey: EnvironmentKey { static let defaultValue = false }
private struct MarkdownEnablesLatexCopyPopoverKey: EnvironmentKey { static let defaultValue = true }
private struct MarkdownLinkifiesBareURLsKey: EnvironmentKey { static let defaultValue = true }
private struct MarkdownRichStreamingCharacterLimitKey: EnvironmentKey { static let defaultValue: Int? = nil }
private struct MarkdownMermaidRendererKey: EnvironmentKey { static let defaultValue: MermaidBlockRenderer?? = nil }
private struct MarkdownActionHandlersKey: EnvironmentKey { static let defaultValue = MarkdownActionHandlers.default }

extension EnvironmentValues {
    var markdownShowsCodeLineNumbers: Bool {
        get { self[MarkdownShowsCodeLineNumbersKey.self] }
        set { self[MarkdownShowsCodeLineNumbersKey.self] = newValue }
    }
    var markdownDefersCodeHighlightUpgrade: Bool {
        get { self[MarkdownDefersCodeHighlightUpgradeKey.self] }
        set { self[MarkdownDefersCodeHighlightUpgradeKey.self] = newValue }
    }
    var markdownEnablesLatexCopyPopover: Bool {
        get { self[MarkdownEnablesLatexCopyPopoverKey.self] }
        set { self[MarkdownEnablesLatexCopyPopoverKey.self] = newValue }
    }
    var markdownLinkifiesBareURLs: Bool {
        get { self[MarkdownLinkifiesBareURLsKey.self] }
        set { self[MarkdownLinkifiesBareURLsKey.self] = newValue }
    }
    var markdownRichStreamingCharacterLimit: Int? {
        get { self[MarkdownRichStreamingCharacterLimitKey.self] }
        set { self[MarkdownRichStreamingCharacterLimitKey.self] = newValue }
    }
    var markdownMermaidRenderer: MermaidBlockRenderer?? {
        get { self[MarkdownMermaidRendererKey.self] }
        set { self[MarkdownMermaidRendererKey.self] = newValue }
    }
    var markdownActionHandlers: MarkdownActionHandlers {
        get { self[MarkdownActionHandlersKey.self] }
        set { self[MarkdownActionHandlersKey.self] = newValue }
    }
}

public extension View {
    func markdownShowsCodeLineNumbers(_ shows: Bool) -> some View {
        environment(\.markdownShowsCodeLineNumbers, shows)
    }

    func markdownDefersCodeHighlightUpgrade(_ defers: Bool) -> some View {
        environment(\.markdownDefersCodeHighlightUpgrade, defers)
    }

    func markdownEnablesLatexCopyPopover(_ enabled: Bool) -> some View {
        environment(\.markdownEnablesLatexCopyPopover, enabled)
    }

    func markdownLinkifiesBareURLs(_ enabled: Bool) -> some View {
        environment(\.markdownLinkifiesBareURLs, enabled)
    }

    func markdownRichStreamingCharacterLimit(_ limit: Int?) -> some View {
        environment(\.markdownRichStreamingCharacterLimit, limit)
    }

    func markdownMermaidRenderer(_ renderer: MermaidBlockRenderer?) -> some View {
        environment(\.markdownMermaidRenderer, .some(renderer))
    }

    func markdownActionHandlers(_ handlers: MarkdownActionHandlers) -> some View {
        environment(\.markdownActionHandlers, handlers)
    }
}
