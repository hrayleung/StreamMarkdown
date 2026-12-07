import SwiftUI

public struct MermaidBlockView: View {
    private let source: String
    @State private var height: CGFloat = 60

    public init(source: String) {
        self.source = source
    }

    public var body: some View {
        MermaidWebViewHost(payload: source, height: $height)
            .frame(height: max(60, height))
            .padding(.vertical, 4)
    }
}
