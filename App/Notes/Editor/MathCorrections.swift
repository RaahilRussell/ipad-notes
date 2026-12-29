import UIKit

/// Suggestions only. The recognizer and calculator never read this list.
@MainActor private enum MathCorrections {
    private static let key = "LocalMathCorrections.v1"
    private static var defaults: UserDefaults? {
        ProcessInfo.processInfo.environment["NOTES_TEST_LIBRARY"] == nil ? .standard : nil
    }
    private static var entries: [[String]] {
        defaults?.array(forKey: key) as? [[String]] ?? []
    }
    static func suggestion(for original: String) -> String? {
        entries.first { $0.count == 2 && $0.first == original }?.last
    }
    static func set(_ correction: String?, for original: String) {
        var updated = entries.filter { $0.first != original }
        if let correction, correction != original {
            updated.insert([original, correction], at: 0)
        }
        defaults?.set(Array(updated.prefix(64)), forKey: key)
    }
    static func forgetAll() { defaults?.removeObject(forKey: key) }
    static var hasEntries: Bool { !entries.isEmpty }
}

extension WrittenMathView {
    func correctionActions(for line: WrittenLine) -> [UIMenuElement] {
        guard !line.source.isEmpty, !line.indices.isEmpty, line.source.utf8.count <= 512 else { return [] }
        let previous = MathCorrections.suggestion(for: line.source)
        var actions: [UIMenuElement] = [
            UIAction(title: previous == nil ? "Correct Reading…" : "Review Saved Correction…") { [weak self] _ in
                self?.review(line, previous: previous)
            }
        ]
        if previous != nil {
            actions.append(UIAction(title: "Forget This Correction") { _ in
                MathCorrections.set(nil, for: line.source)
            })
        }
        if MathCorrections.hasEntries {
            actions.append(UIAction(title: "Forget All Corrections", attributes: .destructive) { _ in
                MathCorrections.forgetAll()
            })
        }
        return actions
    }

    private func review(_ line: WrittenLine, previous: String?) {
        guard lines.contains(line), var presenter = window?.rootViewController else { return }
        while let next = presenter.presentedViewController { presenter = next }
        let message = "Read as \(line.source)\nReplace this ink with editable typed math. Remembering saves a suggestion on this iPad for the same reading across notes. It is never applied automatically."
        let alert = UIAlertController(title: previous == nil ? "Correct Reading" : "Review Saved Correction", message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = previous ?? line.source
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
            field.smartDashesType = .no
            field.smartQuotesType = .no
            field.clearButtonMode = .whileEditing
        }
        for remember in [false, true] {
            let action = UIAlertAction(title: remember ? "Replace and Remember" : "Replace Once", style: .default) { [weak self, weak alert] _ in
                guard let self, self.lines.contains(line),
                      let value = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !value.isEmpty, value.utf8.count <= 512 else { return }
                if remember { MathCorrections.set(value, for: line.source) }
                self.retype?(line, value)
            }
            alert.addAction(action)
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        presenter.present(alert, animated: true)
    }
}
