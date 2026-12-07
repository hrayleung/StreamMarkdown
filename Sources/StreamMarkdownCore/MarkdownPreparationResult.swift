import Foundation

public enum MarkdownRepairMode: String, Equatable, Sendable {
    case none
    case repaired
}

public struct MarkdownPreparationDiagnostics: Equatable, Sendable {
    public let repairMode: MarkdownRepairMode
    public let anomalyScoreBefore: Int
    public let anomalyScoreAfter: Int
}

public struct PreparedMarkdownResult: Equatable, Sendable {
    public let text: String
    public let didChange: Bool
    public let diagnostics: MarkdownPreparationDiagnostics
}

extension PreparedMarkdownResult {
    static func passthrough(_ text: String) -> Self {
        Self(
            text: text,
            didChange: false,
            diagnostics: MarkdownPreparationDiagnostics(
                repairMode: .none,
                anomalyScoreBefore: 0,
                anomalyScoreAfter: 0
            )
        )
    }
}
