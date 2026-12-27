import UIKit

extension UIViewController {
    func presentError(_ error: Error, title: String = "That didn't work") {
        AppLogger.error("\(title): \(error.localizedDescription)", .actions)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        let alert = UIAlertController(title: title, message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func promptForText(title: String, message: String? = nil, initial: String, confirm: String, completion: @escaping (String) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = initial
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        let action = UIAlertAction(title: confirm, style: .default) { [weak alert] _ in
            let text = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, text != initial { completion(text) }
        }
        alert.addAction(action)
        alert.preferredAction = action
        present(alert, animated: true)
    }
}
