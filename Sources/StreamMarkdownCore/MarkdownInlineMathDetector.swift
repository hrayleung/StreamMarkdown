import Foundation

public enum MarkdownInlineMathDetector {
    public enum Segment: Equatable, Sendable {
        case text(String)
        /// `inner` is the LaTeX to render; `original` is the full delimited
        /// source to show verbatim if rendering fails.
        case math(inner: String, original: String)
    }

    /// Quick reject so the ~majority of prose runs skip the scan entirely.
    public static func mightContainMath(_ s: String) -> Bool {
        s.contains("$") || s.contains("\\(")
    }

    public static func split(_ s: String) -> [Segment] {
        guard mightContainMath(s) else { return [.text(s)] }

        let chars = Array(s)
        let n = chars.count
        var segments: [Segment] = []
        var textStart = 0
        var i = 0

        func flushText(upTo end: Int) {
            if end > textStart {
                segments.append(.text(String(chars[textStart..<end])))
            }
        }

        while i < n {
            let c = chars[i]

            if c == "\\", i + 1 < n {
                // \( … \) explicit inline math.
                if chars[i + 1] == "(", let close = findParenClose(chars, from: i + 2) {
                    let inner = String(chars[(i + 2)..<close])
                    if isPlausibleInlineMath(inner) {
                        flushText(upTo: i)
                        segments.append(.math(inner: inner, original: "\\(" + inner + "\\)"))
                        i = close + 2
                        textStart = i
                        continue
                    }
                }
                // Any other backslash escape (incl. \$) — pass both chars through as text.
                i += 2
                continue
            }

            if c == "$" {
                // Opening `$`: needs a following non-space, non-`$`.
                if i + 1 < n, chars[i + 1] != "$", !chars[i + 1].isWhitespace,
                   let close = findDollarClose(chars, from: i + 1) {
                    let inner = String(chars[(i + 1)..<close])
                    if isPlausibleInlineMath(inner) {
                        flushText(upTo: i)
                        segments.append(.math(inner: inner, original: "$" + inner + "$"))
                        i = close + 1
                        textStart = i
                        continue
                    }
                }
                i += 1
                continue
            }

            i += 1
        }

        flushText(upTo: n)
        return segments.isEmpty ? [.text(s)] : segments
    }

    /// Keep the heuristic conservative around CJK prose (including unsupported
    /// inline `\text{中文}`), with a narrow exception for symbol separators.
    /// Without this, two stray `$` characters around a
    /// CJK ticker list (`$AAPL、$TSLA`) or half a paragraph apart would be
    /// rendered as one garbage math span, swallowing the prose between.
    private static let inlineMathMaxLength = 120

    private static func isPlausibleInlineMath(_ inner: String) -> Bool {
        guard !inner.isEmpty, inner.count <= inlineMathMaxLength else { return false }
        return !inner.unicodeScalars.contains { scalar in
            let v = scalar.value
            // LLMs commonly separate symbols with a Chinese comma, e.g.
            // \(\gamma_X、\gamma_O\). Keep ticker lists guarded: a separator
            // is accepted only alongside an explicit LaTeX command.
            if (v == 0x3001 || v == 0xFF0C), inner.contains("\\") { return false }
            return (0x2E80...0x303E).contains(v)      // CJK radicals + symbols/punctuation
                || v == 0x3000                        // ideographic space
                || (0x3041...0x30FF).contains(v)      // hiragana + katakana
                || (0x3400...0x4DBF).contains(v)      // CJK extension A
                || (0x4E00...0x9FFF).contains(v)      // CJK unified ideographs
                || (0xAC00...0xD7A3).contains(v)      // hangul syllables
                || (0xF900...0xFAFF).contains(v)      // CJK compatibility ideographs
                || (0xFE30...0xFE4F).contains(v)      // CJK compatibility forms
                || (0xFF00...0xFF65).contains(v)      // fullwidth forms + CJK punct
                || (0x20000...0x2FFFD).contains(v)    // CJK extension B+
        }
    }

    /// Finds a valid closing `$` index for math opened at `from`. Skips escaped
    /// `\$`; the close must be preceded by a non-space and not followed by a
    /// digit. The scan is bounded by `inlineMathMaxLength`: a farther close is
    /// guaranteed to be rejected anyway, and bounding here prevents repeated
    /// stray `$` openers from rescanning an entire long paragraph (O(n²)).
    private static func findDollarClose(_ chars: [Character], from: Int) -> Int? {
        let n = chars.count
        var j = from
        while j < n, j - from <= inlineMathMaxLength {
            if chars[j] == "\\" { j += 2; continue }
            if chars[j] == "$" {
                if j > from, !chars[j - 1].isWhitespace, (j + 1 >= n || !chars[j + 1].isNumber) {
                    return j
                }
                // Otherwise keep scanning — handles "$5 and $10" without matching.
            }
            j += 1
        }
        return nil
    }

    /// Returns the index of the backslash in the closing `\)`. Like dollar
    /// math, an overlong candidate cannot be rendered, so the scan stops once
    /// the maximum valid inline span length is exceeded.
    private static func findParenClose(_ chars: [Character], from: Int) -> Int? {
        let n = chars.count
        var j = from
        while j < n - 1, j - from <= inlineMathMaxLength {
            if chars[j] == "\\" {
                if chars[j + 1] == ")" { return j }
                j += 2
                continue
            }
            j += 1
        }
        return nil
    }

}
