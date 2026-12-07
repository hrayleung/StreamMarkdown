import StreamMarkdownCore
import Combine
import Foundation
import Markdown
import os

/// Process-wide LRU cache for parsed markdown blocks. Per-view caches died
/// with the view (`@StateObject`), so opening a long conversation re-parsed
/// every message even when the user had just scrolled past it a second ago.
/// Lives for the app's lifetime; capped to bound memory.
public enum MarkdownRenderCache {
    public struct Key: Hashable, Sendable {
        public let markdownText: String
        public let isStreaming: Bool
        public let renderPlainText: Bool
        public let linkifiesBareURLs: Bool
        public let themeIdentity: UInt64

        /// Precomputed once when the render request is created. The synthesized
        /// `Hashable` implementation used to hash the full markdown payload on
        /// every LRU lookup, `.task(id:)` comparison, and in-flight lookup. A
        /// growing streaming response therefore paid O(document length) several
        /// times per UI flush before parsing even began.
        public let contentFingerprint: UInt64
        public let contentByteCount: Int

        public init(
            markdownText: String,
            isStreaming: Bool,
            renderPlainText: Bool,
            linkifiesBareURLs: Bool = true,
            themeIdentity: UInt64
        ) {
            self.markdownText = markdownText
            self.isStreaming = isStreaming
            self.renderPlainText = renderPlainText
            self.linkifiesBareURLs = linkifiesBareURLs
            self.themeIdentity = themeIdentity
            var fingerprint = FNVHasher()
            fingerprint.combine(markdownText)
            self.contentFingerprint = fingerprint.value
            self.contentByteCount = markdownText.utf8.count
        }

        public static func == (lhs: Key, rhs: Key) -> Bool {
            lhs.isStreaming == rhs.isStreaming
                && lhs.renderPlainText == rhs.renderPlainText
                && lhs.linkifiesBareURLs == rhs.linkifiesBareURLs
                && lhs.themeIdentity == rhs.themeIdentity
                && lhs.contentByteCount == rhs.contentByteCount
                && lhs.contentFingerprint == rhs.contentFingerprint
                // Keep equality collision-safe. In the overwhelmingly common
                // case both strings share storage, so this is constant-time.
                && lhs.markdownText == rhs.markdownText
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(contentFingerprint)
            hasher.combine(contentByteCount)
            hasher.combine(isStreaming)
            hasher.combine(renderPlainText)
            hasher.combine(linkifiesBareURLs)
            hasher.combine(themeIdentity)
        }
    }

    public struct Value: @unchecked Sendable {
        let blocks: [MarkdownBlock]
        let groups: [MarkdownRenderGroup]
        let layout: MarkdownAnchorLayout
    }

    public struct PrewarmItem: Hashable, Sendable {
        public let markdownText: String
        public let renderPlainText: Bool
        public let linkifiesBareURLs: Bool

        public init(markdownText: String, renderPlainText: Bool, linkifiesBareURLs: Bool = true) {
            self.markdownText = markdownText
            self.renderPlainText = renderPlainText
            self.linkifiesBareURLs = linkifiesBareURLs
        }
    }

    private static let capacity = 256
    /// Byte ceiling for the estimated size of cached parses. A count limit
    /// alone lets 256 code-heavy messages (each cached at roughly 10× its
    /// source size across blocks + groups + layout) grow into the hundreds of
    /// MB; typical conversations stay far below this budget, so eviction only
    /// kicks in where it matters.
    private static let costBudget = 32 * 1024 * 1024
    private static let storage = OSAllocatedUnfairLock<Storage>(
        initialState: Storage(capacity: capacity, costBudget: costBudget)
    )

    /// Full purge for memory-pressure response. Rows re-parse through the
    /// normal async coordinator path on their next lookup.
    static func purgeForMemoryPressure() {
        purge()
    }

    public static func purge() {
        storage.withLock { $0.removeAll() }
    }

    /// Fires (throttled, on main) after inserts. Observing process-wide cache
    /// fills lets a recycled row adopt work completed by prewarm or another
    /// row without tying correctness to a particular SwiftUI task lifecycle.
    private static let insertSignal = PassthroughSubject<Void, Never>()
    public static let insertNotifications: AnyPublisher<Void, Never> = insertSignal
        .throttle(for: .milliseconds(120), scheduler: DispatchQueue.main, latest: true)
        .eraseToAnyPublisher()

    public static func tryGet(key: Key) -> Value? {
        storage.withLock { $0.lookup(key) }
    }

    public static func insert(_ value: Value, forKey key: Key) {
        storage.withLock { $0.insert(value, forKey: key) }
        insertSignal.send()
    }

    public static func get(key: Key, theme: MarkdownTheme) -> Value {
        if let cached = tryGet(key: key) { return cached }
        let value = compute(key: key, theme: theme)
        insert(value, forKey: key)
        return value
    }

    /// Off-main pre-warm. Given the text payloads that will eventually be
    /// rendered by `StreamMarkdownView`, computes each with the same
    /// plain-text-vs-markdown mode the row will use so the LRU is populated
    /// before the recycling timeline instantiates the corresponding row.
    /// Eliminates the placeholder → content swap users see when scrolling
    /// into a fresh message in a long conversation.
    ///
    /// `items` are consumed front-to-back; callers that want the user's
    /// most-likely-visible messages cached first (e.g., the bottom of a
    /// pin-to-bottom outer vertical scroll host) should pre-reverse the input. Already-
    /// cached entries are skipped without dispatching, so re-invocations
    /// for a growing message list are cheap.
    ///
    /// Runs the per-item parse on a background `TaskGroup` with low bounded
    /// concurrency so pre-warm cannot steal every core from the foreground
    /// TextKit layout happening during conversation open. Returns a `Task`
    /// the caller can cancel.
    @discardableResult
    @MainActor
    public static func prewarm(
        items: [PrewarmItem],
        theme: MarkdownTheme = .default,
        concurrency: Int = 2
    ) -> Task<Void, Never> {
        guard !items.isEmpty else {
            return Task {}
        }
        // Defend against a misconfigured caller passing 0 or a negative
        // value, which would make the seeding loop skip every text.
        let workerCount = max(1, concurrency)
        return Task.detached(priority: .utility) {
            await warm(
                items: items,
                theme: theme,
                workerCount: workerCount,
                priority: .utility
            )
        }
    }

    /// Completes the stable parse before a streaming row is replaced by its
    /// persisted message row. The user keeps seeing the already-laid-out stream
    /// while this runs, then the final row lands as a synchronous LRU hit instead
    /// of exposing raw Markdown for an unbounded placeholder interval.
    @MainActor
    public static func prepareForImmediateDisplay(
        items: [PrewarmItem],
        theme: MarkdownTheme = .default,
        concurrency: Int = 2
    ) async {
        guard !items.isEmpty else { return }
        await warm(
            items: items,
            theme: theme,
            workerCount: max(1, concurrency),
            priority: .userInitiated
        )
    }

    private static func warm(
        items: [PrewarmItem],
        theme: MarkdownTheme,
        workerCount: Int,
        priority: TaskPriority
    ) async {
        await withTaskGroup(of: Void.self) { group in
            var inFlight = 0
            var iterator = items.makeIterator()

            @Sendable func makeChild(_ item: PrewarmItem) -> (@Sendable () async -> Void) {
                {
                    if Task.isCancelled { return }
                    let text = item.markdownText
                    guard !text.isEmpty else { return }
                    let key = Key(
                        markdownText: text,
                        isStreaming: false,
                        renderPlainText: item.renderPlainText,
                        linkifiesBareURLs: item.linkifiesBareURLs,
                        themeIdentity: theme.cacheIdentity
                    )
                    guard tryGet(key: key) == nil else { return }
                    _ = await MarkdownParseService.parse(
                        key: key,
                        theme: theme,
                        priority: priority
                    )
                }
            }

            while inFlight < workerCount, let next = iterator.next() {
                group.addTask(operation: makeChild(next))
                inFlight += 1
            }
            while await group.next() != nil {
                if Task.isCancelled { break }
                if let next = iterator.next() {
                    group.addTask(operation: makeChild(next))
                }
            }
        }
    }

    public static func compute(key: Key, theme: MarkdownTheme) -> Value {
        if key.renderPlainText {
            let block = MarkdownBlock.paragraph(InlineRun(
                attributedString: NSAttributedString(
                    string: key.markdownText,
                    attributes: [.font: theme.bodyFont, .foregroundColor: theme.baseColor]
                ),
                plainText: key.markdownText,
                linkURLs: []
            ))
            let groups = MarkdownGroupBuilder.build(blocks: [block], theme: theme)
            let layout = MarkdownAnchorLayoutBuilder.build(groups: groups)
            return Value(blocks: [block], groups: groups, layout: layout)
        }

        let displayMath = MarkdownExtensionPreprocessor.preprocess(key.markdownText)
        let inlineMath = MarkdownInlineMathPreprocessor.prepare(displayMath)
        let preprocessed = MarkdownRenderPreparation.prepareForRender(inlineMath.text, isStreaming: key.isStreaming).text
        // NOTE: `.parseBlockDirectives` is deliberately absent. Nothing in
        // the app consumes `BlockDirective` nodes, and with the option on,
        // ordinary prose like `@media (max-width: 600px) { … }` or
        // `@Observable class Foo` parses as a directive that consumes the
        // following lines into its children — mangling visible content.
        let document = Document(parsing: preprocessed, options: [.parseSymbolLinks])
        let walker = MarkdownASTWalker(theme: theme, isStreaming: key.isStreaming, linkifiesBareURLs: key.linkifiesBareURLs)
        let blocks = walker.walk(document: document, source: preprocessed, inlineMath: inlineMath)
        let groups = MarkdownGroupBuilder.build(blocks: blocks, theme: theme)
        let layout = MarkdownAnchorLayoutBuilder.build(groups: groups)
        return Value(blocks: blocks, groups: groups, layout: layout)
    }
}

extension MarkdownRenderCache {
    fileprivate struct Storage {
        private struct Entry {
            let value: Value
            let cost: Int
            var lastAccess: UInt64
        }

        private var entries: [Key: Entry] = [:]
        private var accessClock: UInt64 = 0
        private var totalCost = 0
        let capacity: Int
        let costBudget: Int

        init(capacity: Int, costBudget: Int) {
            self.capacity = capacity
            self.costBudget = costBudget
        }

        mutating func lookup(_ key: Key) -> Value? {
            guard var entry = entries[key] else { return nil }
            accessClock &+= 1
            entry.lastAccess = accessClock
            entries[key] = entry
            return entry.value
        }

        mutating func insert(_ value: Value, forKey key: Key) {
            accessClock &+= 1
            // ~10× source size covers the three parallel representations in a
            // Value (per-block attributed strings, combined group strings,
            // anchor-layout flat text) plus struct overhead.
            let cost = 512 + key.contentByteCount * 10
            if let replaced = entries[key] {
                totalCost -= replaced.cost
            }
            entries[key] = Entry(value: value, cost: cost, lastAccess: accessClock)
            totalCost += cost
            while entries.count > capacity || totalCost > costBudget {
                guard entries.count > 1, let evicted = entries.min(by: {
                    $0.value.lastAccess < $1.value.lastAccess
                }) else { break }
                totalCost -= evicted.value.cost
                entries[evicted.key] = nil
            }
        }

        mutating func removeAll() {
            entries.removeAll()
            totalCost = 0
        }
    }
}
