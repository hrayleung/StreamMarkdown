import StreamMarkdownCore
import AppKit
import StreamMarkdownMath

/// Inline math (`$…$` / `\(…\)`) support for the prose path. Splits a text run
/// into prose + math segments and renders each math span natively (SwiftMath →
/// `NSImage` → baseline-aligned `NSTextAttachment`). On a parse failure the span
/// degrades to its raw source text — never a WebView.
///
/// Production detection runs on protected source before swift-markdown parses
/// escapes, table separators or emphasis inside the formula. Currency like
/// `$5` is avoided with pandoc's rule: an opening `$` must be followed by a
/// non-space, and a closing `$` must be preceded by a non-space and not
/// followed by a digit.
enum InlineMath {
    typealias Segment = MarkdownInlineMathDetector.Segment

    static func mightContainMath(_ s: String) -> Bool {
        MarkdownInlineMathDetector.mightContainMath(s)
    }

    static func split(_ s: String) -> [Segment] {
        MarkdownInlineMathDetector.split(s)
    }

    // MARK: - Rendering

    private final class Box { let value: NSAttributedString; init(_ v: NSAttributedString) { value = v } }
    private static let cache: NSCache<NSString, Box> = {
        let c = NSCache<NSString, Box>()
        c.countLimit = 1024
        // Values carry rendered bitmaps whose size varies ~20× between a
        // short and a max-length span, so bound bytes as well as count;
        // inserts pass the bitmap size as the cost. A miss just re-renders.
        c.totalCostLimit = 12 * 1024 * 1024
        return c
    }()

    /// An attributed string for one inline-math span: a baseline-aligned image
    /// attachment on success, or the raw delimited source on failure. `nil` is
    /// never returned — callers always get something renderable.
    static func attributedString(inner: String, original: String, font: NSFont, color: NSColor) -> NSAttributedString {
        // Key on `original` (delimiters + inner), not bare `inner`: `$x$` and
        // `\(x\)` share an `inner` but must persist their own delimited source
        // on the attachment, so an inner-only key would hand back whichever
        // spelling rendered first and corrupt the copied/quoted LaTeX.
        // Pass the dynamic `color` through unresolved so `MTMathImage`'s
        // drawing handler resolves it against `NSAppearance.currentDrawing()`
        // at draw time (adapting automatically to Light/Dark mode flips).
        let key = "\(font.fontName)|\(font.pointSize)|\(colorCacheKey(for: color))|\(original)" as NSString
        if let cached = cache.object(forKey: key) { return cached.value }

        let attachment = makeAttachment(inner: inner, original: original, font: font, color: color)
        let result = attachment?.string ?? fallbackString(original: original, font: font, color: color)
        cache.setObject(Box(result), forKey: key, cost: attachment?.bitmapCost ?? original.utf16.count * 2)
        return result
    }

    /// Parse-failure path: show the delimited source as selectable text, but
    /// still tag it with `.smInlineMathSource` so a click opens the copy
    /// popover. Without the tag, SwiftMath-unknown commands (`\dots`, …)
    /// render as raw `$…$` that can only be copied by drag-select.
    private static func fallbackString(original: String, font: NSFont, color: NSColor) -> NSAttributedString {
        let s = NSMutableAttributedString(
            string: original,
            attributes: [.font: font, .foregroundColor: color]
        )
        s.addAttribute(
            .smInlineMathSource,
            value: original,
            range: NSRange(location: 0, length: s.length)
        )
        return s
    }

    private static func makeAttachment(
        inner: String,
        original: String,
        font: NSFont,
        color: NSColor
    ) -> (string: NSAttributedString, bitmapCost: Int)? {
        let image = MTMathImage(
            latex: MathRenderer.normalize(inner),
            fontSize: font.pointSize,
            textColor: color,
            labelMode: .text,
            textAlignment: .left
        )
        let (error, nsImage) = image.asImage()
        guard error == nil, let nsImage else { return nil }

        let attachment = NSTextAttachment()
        attachment.image = nsImage
        // The image's internal baseline sits `descent` above its bottom edge;
        // shifting the attachment down by `descent` lands that baseline on the
        // text baseline.
        attachment.bounds = CGRect(
            x: 0,
            y: -image.descent,
            width: nsImage.size.width,
            height: nsImage.size.height
        )
        let string = NSMutableAttributedString(attributedString: NSAttributedString(attachment: attachment))
        // Carry a font so line metrics around the attachment stay consistent.
        string.addAttribute(.font, value: font, range: NSRange(location: 0, length: string.length))
        // Side-channel the delimited source on the (length-1) attachment glyph
        // so copy/quote can recover the LaTeX the rendered image otherwise
        // erases. Layout-inert; length-preserving (see `smInlineMathSource`).
        string.addAttribute(.smInlineMathSource, value: original, range: NSRange(location: 0, length: string.length))
        // `size` is in points; the backing bitmap renders at Retina scale, so
        // account ~2x per axis for the cache's byte budget.
        let bitmapCost = max(1, Int(nsImage.size.width * nsImage.size.height) * 4 * 4)
        return (string, bitmapCost)
    }

    private static func colorCacheKey(for color: NSColor) -> String {
        func resolvedKey(appearanceName: NSAppearance.Name) -> String {
            guard let appearance = NSAppearance(named: appearanceName) else { return "none" }
            var key = "none"
            appearance.performAsCurrentDrawingAppearance {
                guard let srgb = color.usingColorSpace(.sRGB) else { return }
                var r: CGFloat = 0
                var g: CGFloat = 0
                var b: CGFloat = 0
                var a: CGFloat = 0
                srgb.getRed(&r, green: &g, blue: &b, alpha: &a)
                key = String(format: "%.3f,%.3f,%.3f,%.3f", r, g, b, a)
            }
            return key
        }
        return "srgb-light:\(resolvedKey(appearanceName: .aqua))|srgb-dark:\(resolvedKey(appearanceName: .darkAqua))"
    }
}
