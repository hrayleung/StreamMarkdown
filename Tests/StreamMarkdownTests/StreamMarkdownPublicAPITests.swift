import AppKit
import SwiftUI
import XCTest
@testable import StreamMarkdown
@testable import StreamMarkdownCore

@MainActor
final class StreamMarkdownPublicAPITests: XCTestCase {
    override func setUp() async throws {
        MarkdownRenderCache.purge()
        MarkdownMermaidRegistry.defaultRenderer = nil
    }

    override func tearDown() async throws {
        MarkdownRenderCache.purge()
        MarkdownMermaidRegistry.defaultRenderer = nil
    }

    func testDefaultThemeCacheIdentityIsStableAcrossInstances() {
        XCTAssertEqual(MarkdownTheme.default.cacheIdentity, MarkdownTheme.default.cacheIdentity)
    }

    func testThemeFontWeightContributesToCacheIdentity() {
        func theme(bodyFont: NSFont) -> MarkdownTheme {
            MarkdownTheme(
                bodyFont: bodyFont,
                codeFont: .monospacedSystemFont(ofSize: 13, weight: .regular),
                baseColor: .labelColor,
                secondaryColor: .secondaryLabelColor,
                linkColor: .systemBlue,
                inlineCodeBackground: .controlBackgroundColor,
                inlineCodeBorder: .separatorColor,
                blockQuoteBorder: .separatorColor,
                blockQuoteText: .secondaryLabelColor,
                strikethroughLineColor: .labelColor,
                surfaceBackground: .controlBackgroundColor,
                surfaceBorder: .separatorColor,
                surfaceShadow: .shadowColor
            )
        }

        XCTAssertNotEqual(
            theme(bodyFont: .systemFont(ofSize: 15, weight: .regular)).cacheIdentity,
            theme(bodyFont: .systemFont(ofSize: 15, weight: .bold)).cacheIdentity
        )
    }

    func testCustomThemeChangesCacheIdentityAndKeys() {
        let small = MarkdownTheme.system(bodySize: 15)
        let large = MarkdownTheme.system(bodySize: 16)
        XCTAssertNotEqual(small.cacheIdentity, large.cacheIdentity)

        let text = "theme cache identity \(UUID().uuidString)"
        let smallKey = MarkdownRenderCache.Key(
            markdownText: text,
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: small.cacheIdentity
        )
        let largeKey = MarkdownRenderCache.Key(
            markdownText: text,
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: large.cacheIdentity
        )
        XCTAssertNotEqual(smallKey, largeKey)
    }

    func testFinishSmoothlyPrewarmsStableRenderAndFinishesBuffer() async {
        let text = "finish smoothly \(UUID().uuidString)"
        let buffer = StreamingMarkdownBuffer(flushInterval: .zero)
        buffer.append(text)

        await buffer.finishSmoothly(theme: .default)

        XCTAssertFalse(buffer.isStreaming)
        let key = MarkdownRenderCache.Key(
            markdownText: text,
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: MarkdownTheme.default.cacheIdentity
        )
        XCTAssertNotNil(MarkdownRenderCache.tryGet(key: key))
    }

    func testFinishSmoothlyPrewarmsUnflushedFinalDelta() async {
        let tail = UUID().uuidString
        let buffer = StreamingMarkdownBuffer(flushInterval: .seconds(30))
        buffer.append("first ")
        buffer.append(tail)

        await buffer.finishSmoothly(theme: .default)

        XCTAssertEqual(buffer.text, "first \(tail)")
        let key = MarkdownRenderCache.Key(
            markdownText: "first \(tail)",
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: MarkdownTheme.default.cacheIdentity
        )
        XCTAssertNotNil(MarkdownRenderCache.tryGet(key: key))
    }

    func testSelectionContextMenuShowsOnlyConfiguredActions() {
        let text = "selectable text for actions"
        let blockID = UUID()
        let view = MarkdownTextView()
        view.setScrubbedAttributedString(NSAttributedString(
            string: text,
            attributes: [.font: NSFont.systemFont(ofSize: 14)]
        ))
        view.setSelectedRange(NSRange(location: 0, length: 10))

        func makeAggregator(actions: MarkdownSelectionActions) -> SelectionAggregator {
            let aggregator = SelectionAggregator(
                anchorID: "anchor",
                actions: actions,
                blocks: [SelectionAggregator.BlockOffsetInfo(id: blockID, offsetInAnchor: 0, plainText: text)],
                persistedHighlights: []
            )
            aggregator.register(blockID: blockID, textView: view)
            aggregator.selectionDidChange(blockID: blockID, localRange: view.selectedRange())
            return aggregator
        }

        let emptyActionsAggregator = makeAggregator(actions: .none)
        view.aggregator = emptyActionsAggregator
        view.blockID = blockID
        var menu = view.menu(for: rightMouseEvent(in: view)) ?? NSMenu()
        XCTAssertFalse(menu.items.contains { $0.title == "Quote Selection" })
        XCTAssertFalse(menu.items.contains { $0.title == "Highlight" })

        let configuredAggregator = makeAggregator(actions: MarkdownSelectionActions(
            onQuote: { _ in },
            onHighlight: { _ in }
        ))
        view.aggregator = configuredAggregator
        menu = view.menu(for: rightMouseEvent(in: view)) ?? NSMenu()
        XCTAssertTrue(menu.items.contains { $0.title == "Quote Selection" })
        XCTAssertTrue(menu.items.contains { $0.title == "Highlight" })
        XCTAssertFalse(menu.items.contains { $0.title == "Remove Highlight" })
    }

    func testMarkdownVerticalScrollHostWinsOverPlainOuterScrollView() {
        final class Host: NSScrollView, MarkdownVerticalScrollHost {}
        let host = Host()
        let horizontal = NSScrollView()
        let leaf = NSView()
        host.addSubview(horizontal)
        horizontal.addSubview(leaf)

        XCTAssertTrue(CodeBlockWheelRouter.enclosingVerticalScrollView(from: leaf) === host)
    }


    func testSyntaxThemeSuppliesHighlightJSNamesAndFallbackPalette() {
        let palette = MarkdownSyntaxPalette(
            keyword: .systemBlue,
            type: .systemRed,
            string: .systemRed,
            number: .systemRed,
            comment: .systemRed,
            function: .systemRed,
            property: .systemRed,
            operator: .systemRed,
            punctuation: .systemRed,
            literal: .systemRed,
            attribute: .systemRed,
            tag: .systemRed,
            selector: .systemRed
        )
        let syntaxTheme = MarkdownSyntaxTheme(
            lightHighlightJSTheme: "custom-light",
            darkHighlightJSTheme: "custom-dark",
            palette: palette
        )
        var theme = MarkdownTheme.default
        theme = MarkdownTheme(
            bodyFont: theme.bodyFont,
            codeFont: theme.codeFont,
            baseColor: theme.baseColor,
            secondaryColor: theme.secondaryColor,
            linkColor: theme.linkColor,
            inlineCodeBackground: theme.inlineCodeBackground,
            inlineCodeBorder: theme.inlineCodeBorder,
            blockQuoteBorder: theme.blockQuoteBorder,
            blockQuoteText: theme.blockQuoteText,
            strikethroughLineColor: theme.strikethroughLineColor,
            surfaceBackground: theme.surfaceBackground,
            surfaceBorder: theme.surfaceBorder,
            surfaceShadow: theme.surfaceShadow,
            syntaxTheme: syntaxTheme
        )

        XCTAssertEqual(
            MarkdownSyntaxHighlighter.highlightJSThemeName(isDarkMode: false, syntaxTheme: syntaxTheme),
            "custom-light"
        )
        XCTAssertEqual(
            MarkdownSyntaxHighlighter.highlightJSThemeName(isDarkMode: true, syntaxTheme: syntaxTheme),
            "custom-dark"
        )

        let highlighted = MarkdownSyntaxHighlighter.highlight(
            "func value() {}",
            language: "swift",
            theme: theme,
            isDarkMode: false,
            useFastFallback: true
        )
        let keywordRange = (highlighted.string as NSString).range(of: "func")
        let color = highlighted.attribute(.foregroundColor, at: keywordRange.location, effectiveRange: nil) as? NSColor
        XCTAssertEqual(color, .systemBlue)
    }

    func testMermaidRegistryInvokesCustomPrewarmHook() {
        final class Counter: @unchecked Sendable {
            var count = 0
        }
        let counter = Counter()
        MarkdownMermaidRegistry.defaultRenderer = MermaidBlockRenderer(
            prewarm: { counter.count += 1 },
            makeView: { source in AnyView(Text(source)) }
        )

        MarkdownMermaidRegistry.requestPrewarmIfConfigured()

        XCTAssertEqual(counter.count, 1)
    }

    func testRenderCachePrewarmAndPurge() async {
        let text = "cache prewarm \(UUID().uuidString)"
        let theme = MarkdownTheme.default
        let key = MarkdownRenderCache.Key(
            markdownText: text,
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: theme.cacheIdentity
        )
        XCTAssertNil(MarkdownRenderCache.tryGet(key: key))

        await MarkdownRenderCache.prepareForImmediateDisplay(
            items: [MarkdownRenderCache.PrewarmItem(markdownText: text, renderPlainText: false)],
            theme: theme,
            concurrency: 1
        )
        XCTAssertNotNil(MarkdownRenderCache.tryGet(key: key))

        MarkdownRenderCache.purge()
        XCTAssertNil(MarkdownRenderCache.tryGet(key: key))
    }

    func testParagraphStyleCacheSeparatesTabStopVariants() {
        let theme = MarkdownTheme.default
        let body = theme.bodyParagraphStyle
        let listAtBodyIndent = theme.listParagraphStyle(
            firstLineHeadIndent: 0,
            headIndent: 0,
            paragraphSpacing: theme.paragraphSpacing
        )
        let bodyAgain = theme.bodyParagraphStyle

        XCTAssertFalse(listAtBodyIndent === body)
        XCTAssertTrue(bodyAgain === body)
        XCTAssertEqual(listAtBodyIndent.tabStops.count, 1)
        XCTAssertEqual(listAtBodyIndent.tabStops.first?.location ?? -1, 0, accuracy: 0.001)
        XCTAssertNotEqual(listAtBodyIndent.tabStops.count, body.tabStops.count)
    }

    func testInitialAttributedTextBlockLinkClickUsesCustomOpenURLHandler() {
        final class URLs {
            var opened: [URL] = []
        }
        let opened = URLs()
        let expected = URL(string: "https://example.com/initial-handler")!
        let handlers = MarkdownActionHandlers(
            onOpenURL: { url in
                opened.opened.append(url)
                return true
            },
            onCopyText: nil
        )
        let attributed = NSAttributedString(
            string: "link",
            attributes: [.font: NSFont.systemFont(ofSize: 14)]
        )
        let host = NSHostingView(
            rootView: AnyView(
                AttributedTextBlock(
                    attributedString: attributed,
                    links: [LinkRange(range: NSRange(location: 0, length: 4), url: expected)]
                )
                .markdownActionHandlers(handlers)
                .frame(width: 120)
            )
        )
        host.frame = NSRect(x: 0, y: 0, width: 120, height: 30)
        host.layoutSubtreeIfNeeded()

        guard let textView = firstMarkdownTextView(in: host) else {
            return XCTFail("no MarkdownTextView hosted")
        }
        guard let coordinator = textView.delegate as? AttributedTextBlock.Coordinator else {
            return XCTFail("missing AttributedTextBlock coordinator")
        }

        XCTAssertTrue(coordinator.textView(textView, clickedOnLink: expected, at: 0))
        XCTAssertEqual(opened.opened, [expected])
    }

    func testMarkdownTextViewDoesNotForwardVerticalWheelByDefault() {
        XCTAssertFalse(MarkdownTextView().forwardsVerticalWheelToOuterScrollView)
    }

    func testRuntimePurgeCachesClearsRenderCache() async {
        let text = "runtime purge \(UUID().uuidString)"
        let theme = MarkdownTheme.default
        let key = MarkdownRenderCache.Key(
            markdownText: text,
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: theme.cacheIdentity
        )

        await MarkdownRenderCache.prepareForImmediateDisplay(
            items: [MarkdownRenderCache.PrewarmItem(markdownText: text, renderPlainText: false)],
            theme: theme,
            concurrency: 1
        )
        XCTAssertNotNil(MarkdownRenderCache.tryGet(key: key))

        StreamMarkdownRuntime.purgeCaches()

        XCTAssertNil(MarkdownRenderCache.tryGet(key: key))
    }

    private func firstMarkdownTextView(in view: NSView) -> MarkdownTextView? {
        if let match = view as? MarkdownTextView { return match }
        for subview in view.subviews {
            if let match = firstMarkdownTextView(in: subview) { return match }
        }
        return nil
    }

    private func rightMouseEvent(in view: NSView) -> NSEvent {
        NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: view.convert(NSPoint(x: 2, y: 2), to: nil),
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )!
    }
}
