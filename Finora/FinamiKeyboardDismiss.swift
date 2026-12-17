import SwiftUI
import UIKit

/// 2026-12-17 (owner): a number pad has no key that closes it, and Finami's pages had no other way, so the keyboard
/// stayed over «Зберегти». Now a tap outside the field being edited closes the keyboard, and a number pad gets a
/// «Готово» bar. The tap still reaches the button or row under it, and a tap in the row of the edited field (its title
/// or its clear button) keeps the keyboard. Typed text is never changed, only the keyboard is closed.
@MainActor final class FinamiKeyboardDismissal {
    static let shared = FinamiKeyboardDismissal()
    /// The field or text view being edited now, from UIKit's own begin and end notifications.
    private(set) weak var editing: UIView?
    private var started = false
    private init() {}

    /// Keyboards that have no key of their own to close them.
    nonisolated static func needsDoneBar(_ type: UIKeyboardType) -> Bool {
        switch type {
        case .numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad: return true
        default: return false
        }
    }

    func start() {
        guard !started else { return }
        started = true
        let center = NotificationCenter.default
        center.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: .main) { note in
            guard let field = note.object as? UITextField else { return }
            MainActor.assumeIsolated { FinamiKeyboardDismissal.shared.began(field) }
        }
        center.addObserver(forName: UITextView.textDidBeginEditingNotification, object: nil, queue: .main) { note in
            guard let view = note.object as? UITextView else { return }
            MainActor.assumeIsolated { FinamiKeyboardDismissal.shared.editing = view }
        }
        for name in [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let view = note.object as? UIView else { return }
                MainActor.assumeIsolated {
                    if FinamiKeyboardDismissal.shared.editing === view { FinamiKeyboardDismissal.shared.editing = nil }
                }
            }
        }
    }

    private func began(_ field: UITextField) {
        editing = field
        // Another bar (a toolbar of the screen) is never replaced.
        guard Self.needsDoneBar(field.keyboardType), field.inputAccessoryView == nil else { return }
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        let done = UIBarButtonItem(primaryAction: UIAction(title: "Готово") { [weak field] _ in _ = field?.resignFirstResponder() })
        done.style = .done
        done.accessibilityIdentifier = "qa.keyboard.done"
        bar.items = [UIBarButtonItem(systemItem: .flexibleSpace), done]
        bar.sizeToFit()
        field.inputAccessoryView = bar
        field.reloadInputViews()
    }

    /// Only the view that was edited when the tap began; a button that moves the focus to another field keeps it.
    func close(_ view: UIView) {
        if editing === view { _ = view.resignFirstResponder() }
    }
}

/// One tap recognizer per window. Sheets are shown in the same window, so it covers them too.
private final class FinamiKeyboardTap: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var target: UIView?
    init() {
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(tapped))
        cancelsTouchesInView = false
        delaysTouchesEnded = false
        delegate = self
    }
    @objc private func tapped() {
        guard state == .ended, let target else { return }
        FinamiKeyboardDismissal.shared.close(target)
    }
    // UIKit calls this when the touch begins, before any button under it acts.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        target = nil
        guard let editing = FinamiKeyboardDismissal.shared.editing, let window = view as? UIWindow, editing.window === window else { return false }
        var touched = touch.view
        while let current = touched {
            if current is UITextField || current is UITextView { return false }
            touched = current.superview
        }
        // The row of the edited field: its title and its clear button keep the keyboard.
        let field = editing.convert(editing.bounds, to: window)
        let row = CGRect(x: window.bounds.minX, y: field.minY - 8, width: window.bounds.width, height: field.height + 16)
        guard !row.contains(touch.location(in: window)) else { return false }
        target = editing
        return true
    }
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

private final class FinamiKeyboardProbe: UIView {
    override init(frame: CGRect) { super.init(frame: frame); isUserInteractionEnabled = false }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Created in code only") }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window else { return }
        FinamiKeyboardDismissal.shared.start()
        guard !(window.gestureRecognizers ?? []).contains(where: { $0 is FinamiKeyboardTap }) else { return }
        window.addGestureRecognizer(FinamiKeyboardTap())
    }
}
private struct FinamiKeyboardProbeView: UIViewRepresentable {
    func makeUIView(context: Context) -> FinamiKeyboardProbe { FinamiKeyboardProbe(frame: .zero) }
    func updateUIView(_ view: FinamiKeyboardProbe, context: Context) {}
}
extension View {
    /// Installs the keyboard closing in the window of this view. Root applies it once.
    func finamiKeyboardDismissal() -> some View {
        background { FinamiKeyboardProbeView().frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true) }
    }
}
