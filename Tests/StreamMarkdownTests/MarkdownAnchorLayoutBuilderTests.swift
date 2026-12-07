import XCTest
@testable import StreamMarkdown
@testable import StreamMarkdownCore

/// Anchor-layout block IDs must be deterministic: a fresh UUID per build
/// defeated `SelectionAggregator.update`'s equality gate on every streaming
/// flush (full highlight re-walk per flush) and grew its registration
/// dictionary without bound.
@MainActor
final class MarkdownAnchorLayoutBuilderTests: XCTestCase {
    private func parsedGroups(_ markdown: String) -> [MarkdownRenderGroup] {
        let theme = MarkdownTheme.resolved(appFontFamily: "", codeFontFamily: "")
        let key = MarkdownRenderCache.Key(
            markdownText: markdown,
            isStreaming: false,
            renderPlainText: false,
            themeIdentity: MarkdownTheme.default.cacheIdentity
        )
        return MarkdownRenderCache.compute(key: key, theme: theme).groups
    }

    func testRepeatedBuildsProduceIdenticalAggregatorBlocks() {
        let markdown = """
        段落一。

        > 引用段落
        >
        > - 嵌套列表项 A
        > - 嵌套列表项 B

        1. 第一项

           续段。

        段落二。
        """
        let groups = parsedGroups(markdown)

        let first = MarkdownAnchorLayoutBuilder.build(groups: groups)
        let second = MarkdownAnchorLayoutBuilder.build(groups: groups)

        XCTAssertFalse(first.aggregatorBlocks.isEmpty)
        XCTAssertEqual(first.aggregatorBlocks, second.aggregatorBlocks)
        XCTAssertEqual(first.flatText, second.flatText)
    }

    func testDistinctPathsProduceDistinctIDs() {
        XCTAssertNotEqual(
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [0]),
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [1])
        )
        XCTAssertNotEqual(
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [0, 1]),
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [0, 2])
        )
        XCTAssertNotEqual(
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [1, 2]),
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [12])
        )
    }

    func testSamePathIsStableAcrossCalls() {
        XCTAssertEqual(
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [3, 1, 4]),
            MarkdownAnchorLayoutBuilder.deterministicBlockID(path: [3, 1, 4])
        )
    }
}
