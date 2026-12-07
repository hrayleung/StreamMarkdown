// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StreamMarkdown",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "StreamMarkdown", targets: ["StreamMarkdown"]),
        .library(name: "StreamMarkdownCore", targets: ["StreamMarkdownCore"]),
        .library(name: "StreamMarkdownMermaid", targets: ["StreamMarkdownMermaid"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", from: "0.6.0"),
        .package(url: "https://github.com/smittytone/HighlighterSwift.git", from: "4.0.0")
    ],
    targets: [
        .target(
            name: "StreamMarkdownMath",
            path: "Sources/StreamMarkdownMath",
            exclude: ["LICENSE"],
            resources: [.copy("mathFonts.bundle")]
        ),
        .target(
            name: "StreamMarkdownCore",
            dependencies: [.product(name: "Markdown", package: "swift-markdown")],
            path: "Sources/StreamMarkdownCore"
        ),
        .target(
            name: "StreamMarkdown",
            dependencies: [
                "StreamMarkdownCore",
                "StreamMarkdownMath",
                .product(name: "Markdown", package: "swift-markdown"),
                .product(name: "Highlighter", package: "HighlighterSwift")
            ],
            path: "Sources/StreamMarkdown"
        ),
        .target(
            name: "StreamMarkdownMermaid",
            dependencies: ["StreamMarkdown"],
            path: "Sources/StreamMarkdownMermaid",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "StreamMarkdownMathTests",
            dependencies: ["StreamMarkdownMath", "StreamMarkdown"],
            path: "Tests/StreamMarkdownMathTests"
        ),
        .testTarget(
            name: "StreamMarkdownCoreTests",
            dependencies: ["StreamMarkdownCore"],
            path: "Tests/StreamMarkdownCoreTests"
        ),
        .testTarget(
            name: "StreamMarkdownTests",
            dependencies: ["StreamMarkdown", "StreamMarkdownCore"],
            path: "Tests/StreamMarkdownTests"
        ),
        .testTarget(
            name: "StreamMarkdownMermaidTests",
            dependencies: ["StreamMarkdownMermaid"],
            path: "Tests/StreamMarkdownMermaidTests"
        )
    ]
)
