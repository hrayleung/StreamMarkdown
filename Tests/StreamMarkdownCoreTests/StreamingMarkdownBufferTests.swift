import XCTest
@testable import StreamMarkdownCore

@MainActor
final class StreamingMarkdownBufferTests: XCTestCase {
    func testFirstTokenFlushesImmediately() {
        let buffer = StreamingMarkdownBuffer(flushInterval: .seconds(10))
        buffer.append("hello")

        XCTAssertEqual(buffer.text, "hello")
        XCTAssertEqual(buffer.revision, 1)
        XCTAssertTrue(buffer.isStreaming)
        XCTAssertTrue(buffer.hasVisibleText)
        XCTAssertEqual(buffer.characterCount, 5)
    }

    func testSubsequentDeltasCoalesceUntilFlushInterval() async throws {
        let buffer = StreamingMarkdownBuffer(flushInterval: .milliseconds(40))
        buffer.append("first")
        buffer.append(" second")
        buffer.append(" third")

        XCTAssertEqual(buffer.text, "first")
        XCTAssertEqual(buffer.revision, 1)

        try await Task.sleep(for: .milliseconds(80))

        XCTAssertEqual(buffer.text, "first second third")
        XCTAssertEqual(buffer.revision, 2)
    }

    func testFlushNowCommitsPendingDeltaSynchronously() {
        let buffer = StreamingMarkdownBuffer(flushInterval: .seconds(10))
        buffer.append("a")
        buffer.append("b")

        XCTAssertEqual(buffer.text, "a")
        buffer.flushNow()

        XCTAssertEqual(buffer.text, "ab")
        XCTAssertEqual(buffer.revision, 2)
    }

    func testFinishCommitsPendingDeltaAndStopsStreaming() {
        let buffer = StreamingMarkdownBuffer(flushInterval: .seconds(10))
        buffer.append("a")
        buffer.append("b")

        buffer.finish()

        XCTAssertEqual(buffer.text, "ab")
        XCTAssertFalse(buffer.isStreaming)
        XCTAssertEqual(buffer.revision, 2)
    }

    func testReplaceInstallsWholeTextAndRebuildsChunks() {
        let buffer = StreamingMarkdownBuffer(maxChunkSize: 8)
        buffer.append("ignored")
        buffer.replace(with: "one\ntwo\nthree", isStreaming: true)

        XCTAssertEqual(buffer.text, "one\ntwo\nthree")
        XCTAssertTrue(buffer.isStreaming)
        XCTAssertEqual(buffer.textChunks.joined(), buffer.text)
        XCTAssertTrue(buffer.textChunks.allSatisfy { $0.count <= 8 })
        XCTAssertEqual(buffer.characterCount, buffer.text.count)
    }

    func testChunksSplitPreferringNewlineBoundaries() {
        let buffer = StreamingMarkdownBuffer(flushInterval: .zero, maxChunkSize: 10)
        buffer.append("12345678\nabcdefgh")

        XCTAssertEqual(buffer.textChunks, ["12345678\n", "abcdefgh"])
    }

    func testResetClearsStateAndRevision() {
        let buffer = StreamingMarkdownBuffer(flushInterval: .zero)
        buffer.append("hello")
        buffer.reset(isStreaming: true)

        XCTAssertEqual(buffer.text, "")
        XCTAssertEqual(buffer.textChunks, [])
        XCTAssertEqual(buffer.revision, 0)
        XCTAssertEqual(buffer.characterCount, 0)
        XCTAssertFalse(buffer.hasVisibleText)
        XCTAssertTrue(buffer.isStreaming)
    }

    func testAutomaticFlushRepeatsAcrossSeparateDeltaWaves() async throws {
        let buffer = StreamingMarkdownBuffer(flushInterval: .milliseconds(30))
        buffer.append("first")

        XCTAssertEqual(buffer.text, "first")
        XCTAssertEqual(buffer.revision, 1)

        buffer.append(" second")
        try await Task.sleep(for: .milliseconds(70))
        XCTAssertEqual(buffer.text, "first second")
        XCTAssertEqual(buffer.revision, 2)

        buffer.append(" third")
        try await Task.sleep(for: .milliseconds(70))
        XCTAssertEqual(buffer.text, "first second third")
        XCTAssertEqual(buffer.revision, 3)

        buffer.append(" fourth")
        try await Task.sleep(for: .milliseconds(70))
        XCTAssertEqual(buffer.text, "first second third fourth")
        XCTAssertEqual(buffer.revision, 4)
    }

    func testAppendWithNonemptyInitialTextStartsStreamingBeforeDeferredFlush() async throws {
        let buffer = StreamingMarkdownBuffer(
            initialText: "initial",
            isStreaming: false,
            flushInterval: .milliseconds(30)
        )

        buffer.append(" delta")

        XCTAssertTrue(buffer.isStreaming)
        XCTAssertEqual(buffer.text, "initial")
        XCTAssertEqual(buffer.revision, 1)

        try await Task.sleep(for: .milliseconds(70))

        XCTAssertEqual(buffer.text, "initial delta")
        XCTAssertEqual(buffer.revision, 2)
    }

    func testWhitespaceOnlyTextIsNotVisible() {
        let buffer = StreamingMarkdownBuffer(flushInterval: .zero)
        buffer.append(" \n\t")

        XCTAssertFalse(buffer.hasVisibleText)
        XCTAssertEqual(buffer.characterCount, 3)
    }
}
