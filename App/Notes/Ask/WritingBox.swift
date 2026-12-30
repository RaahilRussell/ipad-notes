import SwiftUI
import UIKit

/// A place for words with room to write them by hand. It never changes size, because it must hold still under the Pencil.
/// After the Pencil, the system may show only its small Pencil bar in place of the keyboard. The button in the corner brings the keyboard.
struct WritingBox: View {
    @Environment(AppState.self) private var app
    @Binding var text: String
    let hint: String
    var height: CGFloat = 88
    /// Going up puts the cursor in.
    var focus = 0
    var startsFocused = false
    /// The hand rests here while the Pencil writes on the page.
    var isBlocked: () -> Bool = { false }
    @State private var keyboard = 0
    @State private var isWriting = false

    var body: some View {
        WritingField(text: $text, isWriting: $isWriting, hint: hint, focus: focus, keyboard: keyboard, startsFocused: startsFocused, isBlocked: isBlocked)
            .frame(height: height)
            .overlay(alignment: .topLeading) {
                if text.isEmpty, !isWriting { Text(hint).foregroundStyle(Theme.small).padding(.leading, 12).padding(.top, 10).padding(.trailing, Theme.button).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .overlay(alignment: .bottomTrailing) { IconButton(name: "Show Keyboard", symbol: "keyboard", tint: Theme.small) { keyboard += 1 }.modifier(NotWhileWriting()) }
            .overlay(alignment: .topTrailing) { if !text.isEmpty, height >= 2 * Theme.button { IconButton(name: "Clear", symbol: "xmark.circle.fill", tint: Theme.small) { text = "" }.modifier(NotWhileWriting()) } }
            .onChange(of: isWriting) { app.ask.isInBox = isWriting }
            .onDisappear { if isWriting { app.ask.isInBox = false } }
            .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.corner))
            .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
    }
}

private struct WritingField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isWriting: Bool
    let hint: String, focus: Int, keyboard: Int, startsFocused: Bool, isBlocked: () -> Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> Field {
        let v = Field(), c = context.coordinator
        v.text = text
        v.font = .preferredFont(forTextStyle: .body)
        v.adjustsFontForContentSizeCategory = true
        v.textColor = UIColor(Theme.text)
        v.tintColor = Theme.accentUI
        v.backgroundColor = .clear
        // The button in the corner stays free.
        v.textContainerInset = UIEdgeInsets(top: 10, left: 7, bottom: 10, right: Theme.button - 5)
        v.accessibilityLabel = hint
        v.delegate = c
        v.startsFocused = startsFocused
        let scribble = UIScribbleInteraction(delegate: c)
        v.addInteraction(scribble)
        c.scribble = scribble
        return v
    }
    func updateUIView(_ v: Field, context: Context) {
        let c = context.coordinator, old = c.parent
        c.parent = self
        if v.text != text, c.scribble?.isHandlingWriting != true { v.text = text }
        if focus != old.focus { DispatchQueue.main.async { v.becomeFirstResponder(); v.selectedRange = NSRange(location: v.text.utf16.count, length: 0) } }
        if keyboard != old.keyboard { DispatchQueue.main.async { c.bringKeyboard(v) } }
    }

    final class Field: UITextView {
        var startsFocused = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, startsFocused else { return }
            startsFocused = false
            DispatchQueue.main.async { [weak self] in _ = self?.becomeFirstResponder() }
        }
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate, UIScribbleInteractionDelegate {
        var parent: WritingField
        weak var scribble: UIScribbleInteraction?
        /// The keyboard was asked for, so the Pencil only points here until typing ends.
        private var wantsKeyboard = false, isSwapping = false
        /// When the Pencil last came down in here. A resting hand never does that.
        private var pencil = Date.distantPast
        init(_ p: WritingField) { parent = p }

        /// A new start, because a field that has the cursor already keeps the small Pencil bar.
        func bringKeyboard(_ v: UITextView) {
            wantsKeyboard = true
            isSwapping = true
            v.resignFirstResponder()
            // At once, the system sees no change and leaves a hidden keyboard hidden.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
                // A keyboard of its own for a moment, so that the system's one comes back whole and not as its small bar.
                v.inputView = UIView()
                wantsKeyboard = v.becomeFirstResponder()
                v.inputView = nil
                v.reloadInputViews()
                isSwapping = false
            }
        }

        func textViewShouldBeginEditing(_ v: UITextView) -> Bool { !parent.isBlocked() || Date().timeIntervalSince(pencil) < 2 }
        func textViewDidChange(_ v: UITextView) { if parent.text != v.text { parent.text = v.text } }
        func textViewDidEndEditing(_ v: UITextView) {
            if !isSwapping { wantsKeyboard = false }
            if parent.isWriting { parent.isWriting = false }
        }

        func scribbleInteraction(_ i: UIScribbleInteraction, shouldBeginAt p: CGPoint) -> Bool {
            pencil = Date()
            return !wantsKeyboard
        }
        func scribbleInteractionWillBeginWriting(_ i: UIScribbleInteraction) { parent.isWriting = true }
        func scribbleInteractionDidFinishWriting(_ i: UIScribbleInteraction) {
            parent.isWriting = false
            // What was set while the Pencil wrote was held back.
            if let v = i.view as? UITextView, v.text != parent.text { parent.text = v.text }
        }
    }
}
