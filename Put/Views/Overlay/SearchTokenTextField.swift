import AppKit
import SwiftUI

/// Single-line Search text field that forwards editing keys to inline filter logic.
struct SearchTokenTextField: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let fontSize: CGFloat
    let onDeleteBackwardWhenEmpty: () -> Bool
    let onMoveSuggestion: (Int) -> Bool
    let onCommitSuggestion: () -> Bool
    let onEscape: () -> Bool
    let onSpaceWithSuggestion: () -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.font = .systemFont(ofSize: fontSize)
        field.textColor = .labelColor
        field.placeholderString = placeholder
        field.stringValue = text
        field.refusesFirstResponder = false
        field.setAccessibilityLabel("Search Registers")
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.font != .systemFont(ofSize: fontSize) {
            nsView.font = .systemFont(ofSize: fontSize)
        }
        if nsView.placeholderString != placeholder {
            nsView.placeholderString = placeholder
        }
        if let editor = nsView.currentEditor() as? NSTextView {
            if editor.string != text {
                editor.string = text
                editor.selectedRange = NSRange(
                    location: (text as NSString).length,
                    length: 0
                )
            }
        } else if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if isFocused {
            if !context.coordinator.hasRequestedFocus {
                context.coordinator.hasRequestedFocus = true
                DispatchQueue.main.async { [weak nsView] in
                    guard let nsView, let window = nsView.window else { return }
                    guard window.firstResponder !== nsView.currentEditor() else {
                        return
                    }
                    window.makeFirstResponder(nsView)
                    if let editor = nsView.currentEditor() as? NSTextView {
                        editor.selectedRange = NSRange(
                            location: (nsView.stringValue as NSString).length,
                            length: 0
                        )
                    }
                }
            }
        } else {
            context.coordinator.hasRequestedFocus = false
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchTokenTextField
        private var isProgrammaticTextUpdate = false
        var hasRequestedFocus = false

        init(_ parent: SearchTokenTextField) {
            self.parent = parent
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.parent.isFocused else { return }
                self.parent.isFocused = true
            }
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.parent.isFocused else { return }
                self.parent.isFocused = false
            }
        }

        func controlTextDidChange(_ obj: Notification) {
            guard !isProgrammaticTextUpdate,
                let field = obj.object as? NSTextField
            else { return }
            let value = field.currentEditor()?.string ?? field.stringValue
            guard value != parent.text else { return }
            isProgrammaticTextUpdate = true
            parent.text = value
            isProgrammaticTextUpdate = false
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.deleteBackward(_:)):
                guard textView.string.isEmpty else { return false }
                return parent.onDeleteBackwardWhenEmpty()
            case #selector(NSResponder.moveDown(_:)):
                return parent.onMoveSuggestion(1)
            case #selector(NSResponder.moveUp(_:)):
                return parent.onMoveSuggestion(-1)
            case #selector(NSResponder.insertNewline(_:)):
                _ = parent.onCommitSuggestion()
                return true
            case #selector(NSResponder.insertTab(_:)):
                return parent.onCommitSuggestion()
            case #selector(NSResponder.cancelOperation(_:)):
                return parent.onEscape()
            default:
                return false
            }
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            if replacementString == " ", parent.onSpaceWithSuggestion() {
                return false
            }
            return true
        }
    }
}
