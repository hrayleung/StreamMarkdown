import AppKit
import SwiftUI

enum PasteboardHelper {
    @MainActor
    static func writeString(_ string: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
    }
}

struct CopyButton: View {
    let text: String
    var helpText: String = "Copy"
    var copiedHelpText: String = "Copied"
    var isDisabled: Bool? = nil

    @Environment(\.markdownActionHandlers) private var actionHandlers
    @State private var didCopy = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        baseButton
            .buttonStyle(.plain)
            .help(didCopy ? copiedHelpText : helpText)
            .disabled(isDisabled ?? !text.containsNonWhitespace)
    }

    private var baseButton: some View {
        Button {
            copyToPasteboard()
        } label: {
            Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
        }
    }

    @MainActor
    private func copyToPasteboard() {
        if let onCopyText = actionHandlers.onCopyText {
            onCopyText(text)
        } else {
            PasteboardHelper.writeString(text)
        }
        withAnimation(.easeInOut(duration: 0.15)) { didCopy = true }
        resetTask?.cancel()
        resetTask = Task { @MainActor in
            do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
            withAnimation(.easeInOut(duration: 0.15)) { didCopy = false }
        }
    }
}
