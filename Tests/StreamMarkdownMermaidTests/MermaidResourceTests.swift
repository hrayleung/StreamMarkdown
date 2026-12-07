import XCTest
@testable import StreamMarkdown
@testable import StreamMarkdownMermaid

@MainActor
final class MermaidResourceTests: XCTestCase {
    override func setUp() async throws {
        MarkdownMermaidRegistry.defaultRenderer = nil
    }

    override func tearDown() async throws {
        MarkdownMermaidRegistry.defaultRenderer = nil
    }

    func testMermaidResourcesArePresentInModuleBundle() throws {
        let templateURL = try XCTUnwrap(Bundle.streamMarkdownMermaidResources.url(forResource: "mermaid-template", withExtension: "html"))
        let runtimeURL = try XCTUnwrap(Bundle.streamMarkdownMermaidResources.url(forResource: "mermaid-runtime", withExtension: "js"))

        let template = try String(contentsOf: templateURL, encoding: .utf8)
        let runtime = try String(contentsOf: runtimeURL, encoding: .utf8)
        XCTAssertTrue(template.contains(#"src="mermaid-runtime.js""#))
        XCTAssertTrue(template.contains("__smMermaidInit"))
        XCTAssertTrue(template.contains("sm-mermaid-"))
        XCTAssertTrue(runtime.contains("mermaid"))
    }

    func testWebViewRendererConstructsAndInstallRegistersIt() {
        let renderer = MermaidBlockRenderer.webView
        _ = renderer.makeView("graph TD; A-->B")

        StreamMarkdownMermaid.install()
        XCTAssertNotNil(MarkdownMermaidRegistry.defaultRenderer)
    }
}
