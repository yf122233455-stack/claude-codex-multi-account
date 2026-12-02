import SwiftUI
import AppKit

/// A plain text field where Tab fills in `completion` (when the text isn't it
/// already). AppKit's field editor turns Tab into the `insertTab:` command before
/// SwiftUI's `onKeyPress` sees it, so this intercepts that command directly.
struct TabCompletingField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let completion: String
    var autoFocus: Bool = true

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.lineBreakMode = .byTruncatingTail
        field.cell?.usesSingleLineMode = true
        if autoFocus {
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        field.placeholderString = placeholder
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TabCompletingField
        init(_ parent: TabCompletingField) { self.parent = parent }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertTab(_:)),
                  textView.string != parent.completion else { return false }
            textView.string = parent.completion
            textView.setSelectedRange(NSRange(location: (parent.completion as NSString).length, length: 0))
            parent.text = parent.completion
            return true
        }
    }
}
