import XCTest
@testable import StreamMarkdownCore

final class MarkdownLinearScanRegressionTests: XCTestCase {
    func testMalformedDelimiterHeavyInputStaysBoundedAndLossless() {
        let backticks = (1...450)
            .map { String(repeating: "`", count: $0) }
            .joined(separator: "x")
        let strayDollars = String(repeating: "$a ", count: 4_000)
        let input = backticks + "\n" + strayDollars

        let clock = ContinuousClock()
        let elapsed = clock.measure {
            let preserved = MarkdownRenderPreparation.preserveInlineCode(in: input) { $0 }
            XCTAssertEqual(preserved, input)
            _ = MarkdownInlineTokenizer.tokenize(input)
            let mathSegments = MarkdownInlineMathDetector.split(strayDollars)
            XCTAssertEqual(mathSegments, [.text(strayDollars)])
            XCTAssertEqual(MarkdownInlineMathPreprocessor.prepare(input).text, input)
        }

        XCTAssertLessThan(elapsed, .seconds(3))
    }

    func testRegexReplacementWalksProtectedRangesInSourceOrder() {
        let input = Array(repeating: "*protected* - replace", count: 4_000)
            .joined(separator: "\n")
        let protectedRanges = MarkdownInlineTokenizer.emphasisRanges(in: input)

        let clock = ContinuousClock()
        let elapsed = clock.measure {
            let result = MarkdownRenderPreparation.replacingOutsideRanges(
                pattern: "-",
                in: input,
                protectedRanges: protectedRanges,
                with: "+"
            )
            XCTAssertEqual(result.filter { $0 == "+" }.count, 4_000)
            XCTAssertEqual(result.filter { $0 == "*" }.count, 8_000)
        }

        XCTAssertLessThan(elapsed, .seconds(3))
    }
}
