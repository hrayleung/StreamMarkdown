import StreamMarkdownCore
import AppKit
import Foundation

public struct MarkdownHighlightColor: Hashable, Sendable {
    private let lightRGBA: RGBA
    private let darkRGBA: RGBA

    private struct RGBA: Hashable, Sendable {
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double
    }

    public static func rgba(light: (red: Double, green: Double, blue: Double, alpha: Double), dark: (red: Double, green: Double, blue: Double, alpha: Double)) -> MarkdownHighlightColor {
        MarkdownHighlightColor(
            lightRGBA: RGBA(red: light.red, green: light.green, blue: light.blue, alpha: light.alpha),
            darkRGBA: RGBA(red: dark.red, green: dark.green, blue: dark.blue, alpha: dark.alpha)
        )
    }

    public static let yellow = MarkdownHighlightColor.rgba(
        light: (red: 0.9608, green: 0.9098, blue: 0.5176, alpha: 0.78),
        dark: (red: 0.8392, green: 0.6275, blue: 0.1333, alpha: 0.34)
    )

    public var nsColor: NSColor {
        NSColor(name: nil) { appearance in
            let rgba = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? self.darkRGBA : self.lightRGBA
            return NSColor(srgbRed: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.alpha)
        }
    }
}

public struct MarkdownTextHighlight: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let startOffset: Int
    public let endOffset: Int
    public let color: MarkdownHighlightColor

    public init(id: UUID = UUID(), startOffset: Int, endOffset: Int, color: MarkdownHighlightColor = .yellow) {
        self.id = id
        self.startOffset = startOffset
        self.endOffset = endOffset
        self.color = color
    }
}

public struct MarkdownSelectionSnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let anchorID: String
    public let selectedText: String
    public let prefixContext: String?
    public let suffixContext: String?
    public let startOffset: Int
    public let endOffset: Int
    public let matchingHighlightIDs: [UUID]

    public init(
        id: UUID = UUID(),
        anchorID: String,
        selectedText: String,
        prefixContext: String? = nil,
        suffixContext: String? = nil,
        startOffset: Int,
        endOffset: Int,
        matchingHighlightIDs: [UUID] = []
    ) {
        self.id = id
        self.anchorID = anchorID
        self.selectedText = selectedText
        self.prefixContext = prefixContext
        self.suffixContext = suffixContext
        self.startOffset = startOffset
        self.endOffset = endOffset
        self.matchingHighlightIDs = matchingHighlightIDs
    }

    public var isEmpty: Bool {
        selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct MarkdownSelectionActions: Sendable {
    public var onQuote: (@MainActor @Sendable (MarkdownSelectionSnapshot) -> Void)?
    public var onHighlight: (@MainActor @Sendable (MarkdownSelectionSnapshot) -> Void)?
    public var onRemoveHighlights: (@MainActor @Sendable ([UUID]) -> Void)?

    public init(
        onQuote: (@MainActor @Sendable (MarkdownSelectionSnapshot) -> Void)? = nil,
        onHighlight: (@MainActor @Sendable (MarkdownSelectionSnapshot) -> Void)? = nil,
        onRemoveHighlights: (@MainActor @Sendable ([UUID]) -> Void)? = nil
    ) {
        self.onQuote = onQuote
        self.onHighlight = onHighlight
        self.onRemoveHighlights = onRemoveHighlights
    }

    public static let none = MarkdownSelectionActions()
}
