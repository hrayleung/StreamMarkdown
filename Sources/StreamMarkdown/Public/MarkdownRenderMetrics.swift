import Foundation
import os

public struct MarkdownDiagnosticEvent: Sendable {
    public let name: String
    public let fields: [String: String]

    public init(name: String, fields: [String: String] = [:]) {
        self.name = name
        self.fields = fields
    }
}

public enum MarkdownRenderMetrics {
    private static let liveCount = OSAllocatedUnfairLock(initialState: 0)
    @MainActor private static var shadowLayouts = 0
    @MainActor private static var liveMeasureLayouts = 0
    @MainActor private static var midEditMeasurements = 0
    private static let handlerLock = OSAllocatedUnfairLock<(@Sendable (MarkdownDiagnosticEvent) -> Void)?>(initialState: nil)

    public static var liveTextViewCount: Int {
        liveCount.withLock { $0 }
    }

    static func incrementLiveTextViewCount() {
        liveCount.withLock { $0 += 1 }
    }

    static func decrementLiveTextViewCount() {
        liveCount.withLock { $0 -= 1 }
    }

    @MainActor
    public static var shadowLayoutCount: Int {
        shadowLayouts
    }

    @MainActor
    public static var liveMeasureLayoutCount: Int {
        liveMeasureLayouts
    }

    @MainActor
    public static var midEditMeasurementCount: Int {
        midEditMeasurements
    }

    @MainActor
    static func incrementShadowLayouts() {
        shadowLayouts += 1
    }

    @MainActor
    static func incrementLiveMeasureLayouts() {
        liveMeasureLayouts += 1
    }

    @MainActor
    static func incrementMidEditMeasurements() {
        midEditMeasurements += 1
    }

    @MainActor
    public static func reset() {
        shadowLayouts = 0
        liveMeasureLayouts = 0
        midEditMeasurements = 0
    }

    public static var diagnosticHandler: (@Sendable (MarkdownDiagnosticEvent) -> Void)? {
        get { handlerLock.withLock { $0 } }
        set { handlerLock.withLock { $0 = newValue } }
    }

    static func emitDiagnostic(_ event: MarkdownDiagnosticEvent) {
        diagnosticHandler?(event)
    }
}

public enum StreamMarkdownRuntime {
    @MainActor private static var memoryPressureSource: DispatchSourceMemoryPressure?

    public static func purgeCaches() {
        MarkdownSyntaxHighlighter.purgeCacheForMemoryPressure()
        MarkdownRenderCache.purge()
    }

    @MainActor
    public static func installMemoryPressureHandler() {
        guard memoryPressureSource == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak source] in
            guard let event = source?.data else { return }
            MarkdownSyntaxHighlighter.purgeCacheForMemoryPressure()
            if event.contains(.critical) {
                MarkdownRenderCache.purge()
            }
        }
        source.resume()
        memoryPressureSource = source
    }
}
