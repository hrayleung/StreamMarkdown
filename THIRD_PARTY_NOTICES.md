# Third-Party Notices

StreamMarkdown depends on, incorporates, or bundles the following third-party software.

## swift-markdown

- Repository: https://github.com/swiftlang/swift-markdown
- License: Apache License 2.0

swift-markdown provides the CommonMark parser and markup tree used by StreamMarkdownCore and StreamMarkdown.

## HighlighterSwift

- Repository: https://github.com/smittytone/HighlighterSwift
- License: MIT License

HighlighterSwift wraps highlight.js and is used for syntax-token classification in code blocks.

## SwiftMath

- Repository: https://github.com/mgriebling/SwiftMath
- License: MIT License
- Copyright: Copyright (c) 2023 Computer Inspirations

The `StreamMarkdownMath` target incorporates a modified copy of SwiftMath. The local modifications add additional math constructs and rendering integration. The bundled `mathFonts.bundle` also carries a MathChat MIT license notice.

## Bundled math fonts

The math font bundle includes fonts under the SIL Open Font License and the GUST Font License. Relevant license texts are included inside `Sources/StreamMarkdownMath/mathFonts.bundle`:

- `OFL.txt`
- `GUST-FONT-LICENSE.txt`
- `LICENSE`

These fonts are used only by the Core Text math renderer.

## Mermaid

- Repository: https://github.com/mermaid-js/mermaid
- License: MIT License

The optional StreamMarkdownMermaid module bundles a Mermaid runtime JavaScript file for rendering Mermaid diagrams in a `WKWebView`. Mermaid is not required for ordinary Markdown, math, or code rendering.
