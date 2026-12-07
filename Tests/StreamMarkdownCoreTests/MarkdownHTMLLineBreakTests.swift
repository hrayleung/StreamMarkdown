import XCTest
@testable import StreamMarkdownCore

final class MarkdownHTMLLineBreakTests: XCTestCase {
    func testRecognisesBreakTagSpellings() {
        for tag in ["<br>", "<br/>", "<br />", "<BR>", "<Br/>", "<br\t/>", "</br>", "<br  >"] {
            XCTAssertTrue(MarkdownHTMLLineBreak.isBreakTag(tag), "expected \(tag) to be a break tag")
        }
    }

    func testRejectsNonBreakTags() {
        for tag in ["<b>", "<br class=\"x\">", "<break>", "<brx>", "<b r>", "<>", "br", "<bra/>", ""] {
            XCTAssertFalse(MarkdownHTMLLineBreak.isBreakTag(tag), "expected \(tag) not to be a break tag")
        }
    }

    func testBreakOnlyBlockDetection() {
        XCTAssertTrue(MarkdownHTMLLineBreak.isBreakOnlyBlock("<br>\n"))
        XCTAssertTrue(MarkdownHTMLLineBreak.isBreakOnlyBlock("<br/>\n<br />\n"))
        XCTAssertFalse(MarkdownHTMLLineBreak.isBreakOnlyBlock("<br>\n后续正文\n"))
        XCTAssertFalse(MarkdownHTMLLineBreak.isBreakOnlyBlock("<div>\n内容\n</div>\n"))
        XCTAssertFalse(MarkdownHTMLLineBreak.isBreakOnlyBlock("\n"))
    }
}
