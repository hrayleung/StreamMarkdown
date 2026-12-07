import SwiftUI

struct StreamingPlainTextView: View {
    let text: String
    let chunks: [String]?
    let theme: MarkdownTheme

    @State private var memo = Memo()

    var body: some View {
        let rendered = memo.render(text: text, chunks: chunks, theme: theme)
        AttributedTextBlock(
            attributedString: rendered.string,
            contentSignature: rendered.signature
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private final class Memo {
        private struct Key: Equatable {
            let byteCount: Int
            let tailFingerprint: UInt64
            let themeIdentity: UInt64
        }

        private var key: Key?
        private var cached: NSAttributedString?
        private var cachedSignature: UInt64 = 0
        private struct ChunkMetrics {
            let byteCount: Int
            let utf16Count: Int
        }

        private var completeChunkMetrics: [ChunkMetrics] = []
        private var completeChunkByteTotal = 0

        func render(
            text: String,
            chunks: [String]?,
            theme: MarkdownTheme
        ) -> (string: NSAttributedString, signature: UInt64) {
            var tailHasher = FNVHasher()
            tailHasher.combine(String(text.suffix(64)))
            let key = Key(
                byteCount: byteCount(text: text, chunks: chunks),
                tailFingerprint: tailHasher.value,
                themeIdentity: theme.cacheIdentity
            )
            if self.key == key, let cached {
                return (cached, cachedSignature)
            }

            let attributes: [NSAttributedString.Key: Any] = [
                .font: theme.bodyFont,
                .foregroundColor: theme.baseColor,
                .paragraphStyle: theme.bodyParagraphStyle,
            ]
            let source: NSAttributedString
            if let chunks, !chunks.isEmpty {
                let joined = NSMutableAttributedString()
                for chunk in chunks {
                    joined.append(NSAttributedString(string: chunk, attributes: attributes))
                }
                source = joined
            } else {
                source = NSAttributedString(string: text, attributes: attributes)
            }
            let attributed = CJKPunctuationSpacing.applied(to: source)

            var signatureHasher = FNVHasher()
            signatureHasher.combine("streaming-plain")
            signatureHasher.combine(key.byteCount)
            signatureHasher.combine(String(key.tailFingerprint))
            signatureHasher.combine(String(key.themeIdentity))
            let signature = signatureHasher.value

            self.key = key
            cached = attributed
            cachedSignature = signature
            return (attributed, signature)
        }

        /// Streaming chunks are append-only and capped in size. Byte-counting
        /// only the newly completed chunks plus the current tail keeps each
        /// layout probe bounded by the tail chunk rather than the whole stream.
        private func byteCount(text: String, chunks: [String]?) -> Int {
            guard let chunks, !chunks.isEmpty else {
                completeChunkMetrics = []
                completeChunkByteTotal = 0
                return text.utf8.count
            }

            let completeCount = chunks.count - 1
            if completeChunkMetrics.count > completeCount {
                completeChunkMetrics = []
                completeChunkByteTotal = 0
            }
            for index in 0..<min(completeChunkMetrics.count, completeCount)
            where completeChunkMetrics[index].utf16Count != chunks[index].utf16.count {
                completeChunkMetrics = []
                completeChunkByteTotal = 0
                break
            }
            while completeChunkMetrics.count < completeCount {
                let index = completeChunkMetrics.count
                let chunk = chunks[index]
                let metrics = ChunkMetrics(byteCount: chunk.utf8.count, utf16Count: chunk.utf16.count)
                completeChunkMetrics.append(metrics)
                completeChunkByteTotal += metrics.byteCount
            }
            return completeChunkByteTotal + (chunks.last?.utf8.count ?? 0)
        }
    }
}
