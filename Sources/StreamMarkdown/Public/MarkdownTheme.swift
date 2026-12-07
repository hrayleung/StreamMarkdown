import StreamMarkdownCore
import AppKit
import os
import SwiftUI

public struct MarkdownSyntaxPalette: Equatable, @unchecked Sendable {
    public let keyword: NSColor
    public let type: NSColor
    public let string: NSColor
    public let number: NSColor
    public let comment: NSColor
    public let function: NSColor
    public let property: NSColor
    public let `operator`: NSColor
    public let punctuation: NSColor
    public let literal: NSColor
    public let attribute: NSColor
    public let tag: NSColor
    public let selector: NSColor

    public init(
        keyword: NSColor,
        type: NSColor,
        string: NSColor,
        number: NSColor,
        comment: NSColor,
        function: NSColor,
        property: NSColor,
        operator: NSColor,
        punctuation: NSColor,
        literal: NSColor,
        attribute: NSColor,
        tag: NSColor,
        selector: NSColor
    ) {
        self.keyword = keyword
        self.type = type
        self.string = string
        self.number = number
        self.comment = comment
        self.function = function
        self.property = property
        self.operator = `operator`
        self.punctuation = punctuation
        self.literal = literal
        self.attribute = attribute
        self.tag = tag
        self.selector = selector
    }

    public static let `default` = MarkdownSyntaxPalette(
        keyword: dynamicHex(light: 0xA626A4, dark: 0xC678DD),
        type: dynamicHex(light: 0xC18401, dark: 0xE5C07B),
        string: dynamicHex(light: 0x50A14F, dark: 0x98C379),
        number: dynamicHex(light: 0x986801, dark: 0xD19A66),
        comment: dynamicHex(light: 0xA0A1A7, dark: 0x7F848E),
        function: dynamicHex(light: 0x4078F2, dark: 0x61AFEF),
        property: dynamicHex(light: 0xE45649, dark: 0xE06C75),
        operator: dynamicHex(light: 0x0184BC, dark: 0x56B6C2),
        punctuation: dynamicHex(light: 0x383A42, dark: 0xABB2BF),
        literal: dynamicHex(light: 0x986801, dark: 0xD19A66),
        attribute: dynamicHex(light: 0xC18401, dark: 0xE5C07B),
        tag: dynamicHex(light: 0xE45649, dark: 0xE06C75),
        selector: dynamicHex(light: 0xE45649, dark: 0xE06C75)
    )
}

public struct MarkdownSyntaxTheme: Equatable, @unchecked Sendable {
    public let lightHighlightJSTheme: String
    public let darkHighlightJSTheme: String
    public let palette: MarkdownSyntaxPalette
    public let cacheIdentity: UInt64

    public init(
        lightHighlightJSTheme: String = "github",
        darkHighlightJSTheme: String = "github-dark",
        palette: MarkdownSyntaxPalette = .default
    ) {
        self.lightHighlightJSTheme = lightHighlightJSTheme
        self.darkHighlightJSTheme = darkHighlightJSTheme
        self.palette = palette
        var hasher = FNVHasher()
        hasher.combine(lightHighlightJSTheme)
        hasher.combine(darkHighlightJSTheme)
        for color in [palette.keyword, palette.type, palette.string, palette.number, palette.comment, palette.function, palette.property, palette.operator, palette.punctuation, palette.literal, palette.attribute, palette.tag, palette.selector] {
            combineStableColorIdentity(color, into: &hasher)
        }
        self.cacheIdentity = hasher.value
    }
}

/// Resolved palette, typography, geometry, and syntax styling for the native renderer.
public struct MarkdownTheme: Equatable, @unchecked Sendable {
    public let bodyFont: NSFont
    public let codeFont: NSFont
    public let baseColor: NSColor
    public let secondaryColor: NSColor
    public let linkColor: NSColor
    public let inlineCodeBackground: NSColor
    public let inlineCodeBorder: NSColor
    public let blockQuoteBorder: NSColor
    public let blockQuoteText: NSColor
    public let strikethroughLineColor: NSColor
    public let surfaceBackground: NSColor
    public let surfaceBorder: NSColor
    public let surfaceShadow: NSColor
    public let codeCardCornerRadius: CGFloat
    public let tableCornerRadius: CGFloat
    public let htmlBlockCornerRadius: CGFloat
    public let borderWidth: CGFloat
    public let bodyLineHeightMultiple: CGFloat
    public let headingLineHeightMultiple: CGFloat
    public let codeLineHeightMultiple: CGFloat
    public let paragraphSpacing: CGFloat
    public let headingSizeMultipliers: [Int: CGFloat]
    public let syntaxTheme: MarkdownSyntaxTheme
    public let cacheIdentity: UInt64

    public init(
        bodyFont: NSFont,
        codeFont: NSFont,
        baseColor: NSColor,
        secondaryColor: NSColor,
        linkColor: NSColor,
        inlineCodeBackground: NSColor,
        inlineCodeBorder: NSColor,
        blockQuoteBorder: NSColor,
        blockQuoteText: NSColor,
        strikethroughLineColor: NSColor,
        surfaceBackground: NSColor,
        surfaceBorder: NSColor,
        surfaceShadow: NSColor,
        codeCardCornerRadius: CGFloat = 12,
        tableCornerRadius: CGFloat = 6,
        htmlBlockCornerRadius: CGFloat = 6,
        borderWidth: CGFloat = 1,
        bodyLineHeightMultiple: CGFloat = 1.3,
        headingLineHeightMultiple: CGFloat = 1.2,
        codeLineHeightMultiple: CGFloat = 1.3,
        paragraphSpacing: CGFloat = 6,
        headingSizeMultipliers: [Int: CGFloat] = [1: 2.0, 2: 1.5, 3: 1.25, 4: 1.1, 5: 1.0, 6: 0.95],
        syntaxTheme: MarkdownSyntaxTheme = MarkdownSyntaxTheme()
    ) {
        self.bodyFont = bodyFont
        self.codeFont = codeFont
        self.baseColor = baseColor
        self.secondaryColor = secondaryColor
        self.linkColor = linkColor
        self.inlineCodeBackground = inlineCodeBackground
        self.inlineCodeBorder = inlineCodeBorder
        self.blockQuoteBorder = blockQuoteBorder
        self.blockQuoteText = blockQuoteText
        self.strikethroughLineColor = strikethroughLineColor
        self.surfaceBackground = surfaceBackground
        self.surfaceBorder = surfaceBorder
        self.surfaceShadow = surfaceShadow
        self.codeCardCornerRadius = codeCardCornerRadius
        self.tableCornerRadius = tableCornerRadius
        self.htmlBlockCornerRadius = htmlBlockCornerRadius
        self.borderWidth = borderWidth
        self.bodyLineHeightMultiple = bodyLineHeightMultiple
        self.headingLineHeightMultiple = headingLineHeightMultiple
        self.codeLineHeightMultiple = codeLineHeightMultiple
        self.paragraphSpacing = paragraphSpacing
        self.headingSizeMultipliers = headingSizeMultipliers
        self.syntaxTheme = syntaxTheme

        var hasher = FNVHasher()
        for font in [bodyFont, codeFont] {
            hasher.combine(font.fontName)
            hasher.combine(font.fontDescriptor.postscriptName ?? "")
            hasher.combine(Int(font.fontDescriptor.symbolicTraits.rawValue))
            hasher.combine(Double(font.pointSize))
        }
        for color in [baseColor, secondaryColor, linkColor, inlineCodeBackground, inlineCodeBorder, blockQuoteBorder, blockQuoteText, strikethroughLineColor, surfaceBackground, surfaceBorder, surfaceShadow] {
            combineStableColorIdentity(color, into: &hasher)
        }
        for value in [codeCardCornerRadius, tableCornerRadius, htmlBlockCornerRadius, borderWidth, bodyLineHeightMultiple, headingLineHeightMultiple, codeLineHeightMultiple, paragraphSpacing] {
            hasher.combine(Double(value))
        }
        for level in 1...6 { hasher.combine(Double(headingSizeMultipliers[level] ?? 1.0)) }
        hasher.combine(String(syntaxTheme.cacheIdentity))
        self.cacheIdentity = hasher.value
    }

    public static let headingSizeMultipliers: [Int: CGFloat] = [
        1: 2.0,
        2: 1.5,
        3: 1.25,
        4: 1.1,
        5: 1.0,
        6: 0.95,
    ]

    public static let inlineCodeSizeMultiplier: CGFloat = 0.88

    public static let `default`: MarkdownTheme = system()

    public static func system(
        bodySize: CGFloat? = nil,
        bodyFontFamily: String? = nil,
        codeFontFamily: String? = nil,
        codeSizeMultiplier: CGFloat = 0.88
    ) -> MarkdownTheme {
        let resolvedBodySize = bodySize ?? (NSFont.preferredFont(forTextStyle: .body).pointSize * 1.15)
        let body = nsFont(
            familyPreference: bodyFontFamily ?? "",
            size: resolvedBodySize,
            fallback: .systemFont(ofSize: resolvedBodySize)
        )
        let codeSize = resolvedBodySize * codeSizeMultiplier
        let code = nsFont(
            familyPreference: codeFontFamily ?? "",
            size: codeSize,
            fallback: .monospacedSystemFont(ofSize: codeSize, weight: .regular)
        )
        return MarkdownTheme(
            bodyFont: body,
            codeFont: code,
            baseColor: adaptiveBaseColor,
            secondaryColor: adaptiveSecondaryColor,
            linkColor: adaptiveLinkColor,
            inlineCodeBackground: adaptiveInlineCodeBackground,
            inlineCodeBorder: adaptiveInlineCodeBorder,
            blockQuoteBorder: adaptiveBlockQuoteBorder,
            blockQuoteText: adaptiveBlockQuoteText,
            strikethroughLineColor: adaptiveBaseColor,
            surfaceBackground: adaptiveSurfaceBackground,
            surfaceBorder: adaptiveSurfaceBorder,
            surfaceShadow: adaptiveSurfaceShadow
        )
    }

    static func resolved(appFontFamily: String, codeFontFamily: String) -> MarkdownTheme {
        system(bodyFontFamily: appFontFamily, codeFontFamily: codeFontFamily)
    }

    private static func nsFont(familyPreference: String, size: CGFloat, fallback: NSFont) -> NSFont {
        let trimmed = familyPreference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        if let font = NSFontManager.shared.font(withFamily: trimmed, traits: [], weight: 5, size: size) {
            return font
        }
        if let font = NSFont(name: trimmed, size: size) {
            return font
        }
        return fallback
    }
}


/// Dynamic theme colors must contribute their semantic light/dark components,
/// not their object identity. Hashing `ObjectIdentifier` would mint a fresh
/// cache identity for every resolved dynamic-color instance even though the
/// rendered theme is unchanged.
private func combineStableColorIdentity(_ color: NSColor, into hasher: inout FNVHasher) {
    for appearanceName in [NSAppearance.Name.aqua, NSAppearance.Name.darkAqua] {
        guard let appearance = NSAppearance(named: appearanceName) else { continue }
        var components: [CGFloat] = []
        appearance.performAsCurrentDrawingAppearance {
            let resolved = color.usingColorSpace(.deviceRGB) ?? color
            components = resolved.cgColor.components ?? []
        }
        hasher.combine(components.count)
        for component in components {
            hasher.combine(Double(component))
        }
    }
}

private func dynamicHex(light: UInt32, dark: UInt32) -> NSColor {
    NSColor(name: nil) { appearance in
        let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        return NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: 1
        )
    }
}

private func dynamicColor(light: NSColor, dark: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    }
}

private let adaptiveBaseColor = dynamicColor(
    light: NSColor(srgbRed: 0x1D / 255.0, green: 0x1D / 255.0, blue: 0x1F / 255.0, alpha: 1),
    dark: NSColor(srgbRed: 0xF5 / 255.0, green: 0xF5 / 255.0, blue: 0xF7 / 255.0, alpha: 1)
)
private let adaptiveSecondaryColor = dynamicColor(light: NSColor(white: 0, alpha: 0.55), dark: NSColor(white: 1, alpha: 0.62))
private let adaptiveLinkColor = dynamicColor(
    light: NSColor(srgbRed: 0, green: 0x66 / 255.0, blue: 0xCC / 255.0, alpha: 1),
    dark: NSColor(srgbRed: 0x4C / 255.0, green: 0xA6 / 255.0, blue: 1, alpha: 1)
)
private let adaptiveInlineCodeBackground = dynamicColor(
    light: NSColor(calibratedHue: 230.0 / 360.0, saturation: 0.01, brightness: 0.96, alpha: 0.96),
    dark: NSColor(calibratedHue: 220.0 / 360.0, saturation: 0.13, brightness: 0.20, alpha: 0.96)
)
private let adaptiveInlineCodeBorder = dynamicColor(light: NSColor(white: 0, alpha: 0.10), dark: NSColor(white: 1, alpha: 0.12))
private let adaptiveBlockQuoteBorder = dynamicColor(light: NSColor(white: 0, alpha: 0.18), dark: NSColor(white: 1, alpha: 0.18))
private let adaptiveBlockQuoteText = dynamicColor(light: NSColor(white: 0, alpha: 0.66), dark: NSColor(white: 1, alpha: 0.72))
private let adaptiveSurfaceBackground = dynamicColor(
    light: NSColor(srgbRed: 0xF4 / 255.0, green: 0xF4 / 255.0, blue: 0xF7 / 255.0, alpha: 1),
    dark: NSColor(srgbRed: 0x2A / 255.0, green: 0x2A / 255.0, blue: 0x2D / 255.0, alpha: 1)
)
private let adaptiveSurfaceBorder = dynamicColor(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.08))
private let adaptiveSurfaceShadow = dynamicColor(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 0, alpha: 0.45))

extension MarkdownTheme {
    // Cached, immutable `NSParagraphStyle` instances. Allocating a new style
    // on every render disables `NSLayoutManager`'s paragraph-style identity
    // caching (it can no longer detect that adjacent paragraphs share a
    // style), which forces redundant glyph layout. Sharing one instance per
    // exact geometry across the whole process is both cheaper and identity-safe.
    public var bodyParagraphStyle: NSParagraphStyle {
        Self.quantizedParagraphStyle(
            lineHeightMultiple: bodyLineHeightMultiple,
            paragraphSpacing: paragraphSpacing
        )
    }

    /// (Immutable `NSParagraphStyle` copies are thread-safe; the box exists
    /// only because the Sendable conformance is unavailable.)
    private struct CachedStyleBox: @unchecked Sendable { let style: NSParagraphStyle }

    private struct ParagraphStyleKey: Hashable {
        let lineHeightMultiple: Int
        let paragraphSpacing: Int
        let paragraphSpacingBefore: Int
        let firstLineHeadIndent: Int
        let headIndent: Int
        let lineBreakMode: Int
        let includeTabStop: Bool
    }

    private static let paragraphStyleCache = OSAllocatedUnfairLock<[ParagraphStyleKey: CachedStyleBox]>(initialState: [:])

    private static func quantizedParagraphStyle(
        lineHeightMultiple: CGFloat,
        paragraphSpacing: CGFloat,
        paragraphSpacingBefore: CGFloat = 0,
        firstLineHeadIndent: CGFloat = 0,
        headIndent: CGFloat = 0,
        lineBreakMode: NSLineBreakMode = .byWordWrapping,
        includeTabStop: Bool = false
    ) -> NSParagraphStyle {
        func quantized(_ value: CGFloat) -> Int { Int((value * 1000).rounded()) }
        let key = ParagraphStyleKey(
            lineHeightMultiple: quantized(lineHeightMultiple),
            paragraphSpacing: quantized(paragraphSpacing),
            paragraphSpacingBefore: quantized(paragraphSpacingBefore),
            firstLineHeadIndent: quantized(firstLineHeadIndent),
            headIndent: quantized(headIndent),
            lineBreakMode: Int(lineBreakMode.rawValue),
            includeTabStop: includeTabStop
        )
        let box = paragraphStyleCache.withLock { cache -> CachedStyleBox in
            if let cached = cache[key] { return cached }
            let style = NSMutableParagraphStyle()
            style.lineHeightMultiple = lineHeightMultiple
            style.paragraphSpacing = paragraphSpacing
            style.paragraphSpacingBefore = paragraphSpacingBefore
            style.firstLineHeadIndent = firstLineHeadIndent
            style.headIndent = headIndent
            style.lineBreakMode = lineBreakMode
            if includeTabStop {
                style.tabStops = [NSTextTab(textAlignment: .left, location: headIndent)]
                style.defaultTabInterval = 22
            }
            let boxed = CachedStyleBox(style: style.copy() as! NSParagraphStyle)
            cache[key] = boxed
            return boxed
        }
        return box.style
    }

    public func headingParagraphStyle(forLevel level: Int) -> NSParagraphStyle {
        let spacingBefore: CGFloat
        switch max(1, min(6, level)) {
        case 1: spacingBefore = 24
        case 2: spacingBefore = 20
        case 3: spacingBefore = 16
        case 4: spacingBefore = 12
        default: spacingBefore = 10
        }
        return Self.quantizedParagraphStyle(
            lineHeightMultiple: headingLineHeightMultiple,
            paragraphSpacing: paragraphSpacing,
            paragraphSpacingBefore: spacingBefore
        )
    }

    public func listParagraphStyle(
        firstLineHeadIndent: CGFloat,
        headIndent: CGFloat,
        paragraphSpacing spacing: CGFloat
    ) -> NSParagraphStyle {
        Self.quantizedParagraphStyle(
            lineHeightMultiple: bodyLineHeightMultiple,
            paragraphSpacing: spacing,
            firstLineHeadIndent: firstLineHeadIndent,
            headIndent: headIndent,
            includeTabStop: true
        )
    }

    public func indentedHeadingParagraphStyle(level: Int, indent: CGFloat) -> NSParagraphStyle {
        let spacingBefore: CGFloat
        switch max(1, min(6, level)) {
        case 1: spacingBefore = 24
        case 2: spacingBefore = 20
        case 3: spacingBefore = 16
        case 4: spacingBefore = 12
        default: spacingBefore = 10
        }
        return Self.quantizedParagraphStyle(
            lineHeightMultiple: headingLineHeightMultiple,
            paragraphSpacing: paragraphSpacing,
            paragraphSpacingBefore: spacingBefore,
            firstLineHeadIndent: indent,
            headIndent: indent
        )
    }

    public var codeParagraphStyle: NSParagraphStyle {
        Self.quantizedParagraphStyle(
            lineHeightMultiple: codeLineHeightMultiple,
            paragraphSpacing: 0,
            lineBreakMode: .byClipping
        )
    }

    /// Distance from a TextKit-1 `NSTextView`'s top edge down to the first
    /// text baseline, configured with `textContainerInset = .zero`,
    /// `lineFragmentPadding = 0`, and the paragraph style's
    /// `lineHeightMultiple` set to `M`. Used by
    /// `HStack(alignment: .firstTextBaseline)` to align sibling markers
    /// (list bullets, ordered numbers, task checkboxes) to the prose's
    /// first line.
    ///
    /// **Empirically derived** by feeding a known string through a real
    /// `NSLayoutManager` and reading
    /// `lineFragmentRect.minY + location(forGlyphAt: 0).y`. With
    /// `font = SF Pro 14pt` and `M = 1.3`:
    ///
    /// - `naturalLineHeight = ascender + |descender| + leading = 17pt`
    /// - `lineFragmentRect.height = naturalLineHeight × M = 22.1pt`
    /// - **measured baseline = 19.1pt** (≈ `22.1 − 2.95 = lineFragment − |descender|`)
    ///
    /// Earlier we used `ascender + leading` (13.54pt) on the assumption
    /// that `lineHeightMultiple` only stretched the bottom — that was
    /// wrong: the typesetter does push the baseline down by the
    /// multiplier-induced inflation, which is why bullets were floating
    /// ~5pt above the prose they were supposed to be aligned with.
    ///
    /// The formula below matches AppKit's measured behaviour to within
    /// 0.1pt across the font sizes we care about.
    static func firstLineBaselineFromTop(font: NSFont, lineHeightMultiple: CGFloat) -> CGFloat {
        let descender = abs(font.descender)
        let naturalLineHeight = font.ascender + descender + font.leading
        return naturalLineHeight * lineHeightMultiple - descender
    }

    public var firstLineBaselineFromTop: CGFloat {
        Self.firstLineBaselineFromTop(
            font: bodyFont,
            lineHeightMultiple: bodyLineHeightMultiple
        )
    }

    public func firstLineBaselineFromTop(forHeading level: Int) -> CGFloat {
        Self.firstLineBaselineFromTop(
            font: headingFont(forLevel: level),
            lineHeightMultiple: headingLineHeightMultiple
        )
    }

    public func headingFont(forLevel level: Int) -> NSFont {
        let multiplier = headingSizeMultipliers[level] ?? 1.0
        let size = bodyFont.pointSize * multiplier
        if let descriptor = bodyFont.fontDescriptor.withSymbolicTraits(.bold) as NSFontDescriptor? {
            return NSFont(descriptor: descriptor, size: size) ?? NSFont.boldSystemFont(ofSize: size)
        }
        return NSFont.boldSystemFont(ofSize: size)
    }

    public func boldFont() -> NSFont {
        let descriptor = bodyFont.fontDescriptor.withSymbolicTraits(.bold)
        return NSFont(descriptor: descriptor, size: bodyFont.pointSize) ?? NSFont.boldSystemFont(ofSize: bodyFont.pointSize)
    }

    public func italicFont() -> NSFont {
        let descriptor = bodyFont.fontDescriptor.withSymbolicTraits(.italic)
        return NSFont(descriptor: descriptor, size: bodyFont.pointSize) ?? bodyFont
    }

    public func boldItalicFont() -> NSFont {
        let descriptor = bodyFont.fontDescriptor.withSymbolicTraits([.bold, .italic])
        return NSFont(descriptor: descriptor, size: bodyFont.pointSize) ?? bodyFont
    }
}

private struct MarkdownThemeKey: EnvironmentKey {
    static let defaultValue: MarkdownTheme = .default
}

extension EnvironmentValues {
    public var markdownTheme: MarkdownTheme {
        get { self[MarkdownThemeKey.self] }
        set { self[MarkdownThemeKey.self] = newValue }
    }
}

public extension View {
    func markdownTheme(_ theme: MarkdownTheme) -> some View {
        environment(\.markdownTheme, theme)
    }
}
