import AppKit
import XCTest
@testable import StreamMarkdown
@testable import StreamMarkdownCore

/// Coverage for the load-bearing, testable half of the code-block scroll-trap
/// fix: resolving the correct outer vertical scroll view by a superview walk.
/// (Wheel-routing itself depends on AppKit hit-testing and real scroll
/// NSEvents, which have no public initializer.)
@MainActor
final class CodeBlockWheelRoutingTests: XCTestCase {
    private final class VerticalHostScrollView: NSScrollView, MarkdownVerticalScrollHost {}

    func testPrefersMarkdownVerticalScrollHostAcrossNestedHierarchy() {
        let host = VerticalHostScrollView()
        let innerHorizontal = NSScrollView()
        let clip = NSView()
        let document = NSView()
        let leaf = NSView()

        host.addSubview(innerHorizontal)
        innerHorizontal.addSubview(clip)
        clip.addSubview(document)
        document.addSubview(leaf)

        XCTAssertTrue(
            CodeBlockWheelRouter.enclosingVerticalScrollView(from: leaf) === host
        )
    }

    func testSkipsImmediateEnclosingHorizontalScrollView() {
        let outer = NSScrollView()
        let innerHorizontal = NSScrollView()
        let content = NSView()
        let leaf = NSView()

        outer.addSubview(innerHorizontal)
        innerHorizontal.addSubview(content)
        content.addSubview(leaf)

        XCTAssertTrue(
            CodeBlockWheelRouter.enclosingVerticalScrollView(from: leaf) === outer
        )
    }

    func testCanUseImmediateEnclosingScrollViewWhenRequested() {
        let immediate = NSScrollView()
        let leaf = NSView()
        immediate.addSubview(leaf)

        XCTAssertTrue(
            CodeBlockWheelRouter.enclosingVerticalScrollView(
                from: leaf,
                skipsImmediateEnclosingScrollView: false
            ) === immediate
        )
    }

    func testReturnsNilWhenNoScrollViewAncestor() {
        let root = NSView()
        let mid = NSView()
        let leaf = NSView()
        root.addSubview(mid)
        mid.addSubview(leaf)

        XCTAssertNil(CodeBlockWheelRouter.enclosingVerticalScrollView(from: leaf))
    }

    func testReturnsNilForDetachedView() {
        XCTAssertNil(CodeBlockWheelRouter.enclosingVerticalScrollView(from: NSView()))
    }
}
