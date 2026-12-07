import Combine
import Foundation

@MainActor
public final class StreamingMarkdownBuffer: ObservableObject {
    public private(set) var text: String
    public private(set) var revision: Int = 0
    public private(set) var isStreaming: Bool
    public private(set) var textChunks: [String]
    public private(set) var characterCount: Int
    public private(set) var hasVisibleText: Bool
    public let flushInterval: Duration
    public let maxChunkSize: Int

    private var pendingDelta = ""
    private var flushTask: Task<Void, Never>?
    private var hasFlushedForCurrentStream = false

    public init(
        initialText: String = "",
        isStreaming: Bool = false,
        flushInterval: Duration = .milliseconds(50),
        maxChunkSize: Int = 2048
    ) {
        self.text = initialText
        self.isStreaming = isStreaming
        self.flushInterval = flushInterval
        self.maxChunkSize = max(1, maxChunkSize)
        self.textChunks = Self.chunksRebuilt(from: initialText, maxChunkSize: max(1, maxChunkSize))
        self.characterCount = initialText.count
        self.hasVisibleText = initialText.containsNonWhitespace
        self.hasFlushedForCurrentStream = !initialText.isEmpty
    }

    deinit {
        flushTask?.cancel()
    }
    /// Committed text plus any coalesced delta that has not flushed yet.
    /// Package-internal so `StreamMarkdown` can prewarm the exact final
    /// stable render without forcing an intermediate streaming flush.
    package var textIncludingPending: String {
        pendingDelta.isEmpty ? text : text + pendingDelta
    }


    public func append(_ delta: String) {
        guard !delta.isEmpty else { return }
        let startsStreaming = !isStreaming
        pendingDelta.append(delta)
        if flushInterval == .zero || (text.isEmpty && !hasFlushedForCurrentStream) {
            flushPending(markStreaming: startsStreaming)
        } else {
            if startsStreaming {
                objectWillChange.send()
                isStreaming = true
                revision &+= 1
            }
            if flushTask == nil {
                let interval = flushInterval
                flushTask = Task { [weak self] in
                    do {
                        try await Task.sleep(for: interval)
                    } catch {
                        return
                    }
                    guard !Task.isCancelled else { return }
                    self?.flushPending()
                }
            }
        }
    }

    public func replace(with fullText: String, isStreaming: Bool? = nil) {
        flushTask?.cancel()
        flushTask = nil
        objectWillChange.send()
        pendingDelta = ""
        text = fullText
        textChunks = Self.chunksRebuilt(from: fullText, maxChunkSize: maxChunkSize)
        characterCount = fullText.count
        hasVisibleText = fullText.containsNonWhitespace
        if let isStreaming { self.isStreaming = isStreaming }
        hasFlushedForCurrentStream = !fullText.isEmpty
        revision &+= 1
    }

    public func flushNow() {
        flushTask?.cancel()
        flushTask = nil
        flushPending()
    }

    public func finish() {
        flushTask?.cancel()
        flushTask = nil
        let hadPending = !pendingDelta.isEmpty
        let streamingChanged = isStreaming
        guard hadPending || streamingChanged else { return }
        objectWillChange.send()
        if hadPending { commitPendingDelta() }
        isStreaming = false
        revision &+= 1
    }

    public func reset(isStreaming: Bool = false) {
        flushTask?.cancel()
        flushTask = nil
        objectWillChange.send()
        text = ""
        textChunks = []
        pendingDelta = ""
        characterCount = 0
        hasVisibleText = false
        revision = 0
        self.isStreaming = isStreaming
        hasFlushedForCurrentStream = false
    }

    private func flushPending(markStreaming: Bool = false) {
        flushTask = nil
        guard !pendingDelta.isEmpty else {
            if markStreaming && !isStreaming {
                objectWillChange.send()
                isStreaming = true
                revision &+= 1
            }
            return
        }
        objectWillChange.send()
        if markStreaming { isStreaming = true }
        commitPendingDelta()
        revision &+= 1
    }

    private func commitPendingDelta() {
        let delta = pendingDelta
        pendingDelta = ""
        text.append(delta)
        appendDelta(delta, to: &textChunks)
        characterCount += delta.count
        hasVisibleText = hasVisibleText || delta.containsNonWhitespace
        hasFlushedForCurrentStream = true
    }

    private func appendDelta(_ delta: String, to chunks: inout [String]) {
        if chunks.isEmpty {
            chunks.append(delta)
        } else {
            chunks[chunks.count - 1].append(delta)
        }

        while let lastChunk = chunks.last, lastChunk.count > maxChunkSize {
            let maxIndex = lastChunk.index(lastChunk.startIndex, offsetBy: maxChunkSize)
            let candidate = lastChunk[..<maxIndex]
            let splitIndex = candidate.lastIndex(of: "\n").map { lastChunk.index(after: $0) } ?? maxIndex
            let prefix = String(lastChunk[..<splitIndex])
            let suffix = String(lastChunk[splitIndex...])
            chunks[chunks.count - 1] = prefix
            if !suffix.isEmpty { chunks.append(suffix) }
        }
    }

    private static func chunksRebuilt(from text: String, maxChunkSize: Int) -> [String] {
        guard !text.isEmpty else { return [] }
        var chunks: [String] = []
        chunks.append(text)
        while let lastChunk = chunks.last, lastChunk.count > maxChunkSize {
            let maxIndex = lastChunk.index(lastChunk.startIndex, offsetBy: maxChunkSize)
            let candidate = lastChunk[..<maxIndex]
            let splitIndex = candidate.lastIndex(of: "\n").map { lastChunk.index(after: $0) } ?? maxIndex
            let prefix = String(lastChunk[..<splitIndex])
            let suffix = String(lastChunk[splitIndex...])
            chunks[chunks.count - 1] = prefix
            if !suffix.isEmpty { chunks.append(suffix) }
        }
        return chunks
    }
}

extension String {
    public var containsNonWhitespace: Bool {
        contains { !$0.isWhitespace }
    }
}
