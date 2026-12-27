import UIKit

final class AddTorrentViewController: UIViewController {
    private let store: TorrentStore
    private var attachments: [TorrentAttachment] = []
    private var category = ""
    private var isSubmitting = false

    private let textView = UITextView()
    private let placeholder = UILabel()
    private let attachmentStack = UIStackView()
    private let stoppedSwitch = UISwitch()
    private let sequentialSwitch = UISwitch()
    private let skipCheckSwitch = UISwitch()
    private let savePathField = UITextField()
    private let categoryButton = UIButton(configuration: .plain())
    private var addButton: UIBarButtonItem!
    private let initial: IncomingTorrent?

    init(store: TorrentStore, incoming: IncomingTorrent? = nil) {
        self.store = store
        initial = incoming
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Add Torrent"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        addButton = UIBarButtonItem(title: "Add", primaryAction: UIAction { [weak self] _ in self?.submit() })
        addButton.style = .done
        navigationItem.rightBarButtonItem = addButton

        configureTextView()
        attachmentStack.axis = .vertical
        attachmentStack.spacing = 8

        let buttons = UIStackView(arrangedSubviews: [
            sourceButton("Paste", "doc.on.clipboard") { [weak self] in self?.paste() },
            sourceButton("Open File", "folder") { [weak self] in self?.chooseFile() },
        ])
        buttons.spacing = 10
        buttons.distribution = .fillEqually

        let form = UIStackView(arrangedSubviews: [textView, buttons, attachmentStack, makeOptionsCard()])
        form.spacing = 12
        form.setCustomSpacing(20, after: attachmentStack)
        form.setCustomSpacing(20, after: buttons)
        installScrollingForm(form)

        if let initial { accept(initial) }
        updateAddButton()
        loadDefaultSavePath()
    }

    /// Appends what another app or the file picker handed over.
    func accept(_ incoming: IncomingTorrent) {
        append(links: incoming.links)
        attachments += incoming.attachments
        renderAttachments()
        updateAddButton()
    }

    private func configureTextView() {
        textView.font = .preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        textView.backgroundColor = .secondarySystemGroupedBackground
        textView.layer.cornerRadius = 20
        textView.layer.cornerCurve = .continuous
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.keyboardType = .URL
        textView.textContainerInset = UIEdgeInsets(top: 14, left: 10, bottom: 14, right: 10)
        textView.delegate = self
        textView.accessibilityLabel = "Magnet links or torrent URLs"
        textView.heightAnchor.constraint(equalToConstant: 128).isActive = true

        let done = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        done.items = [.flexibleSpace(), UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.view.endEditing(true)
        })]
        textView.inputAccessoryView = done

        placeholder.text = "Magnet links or .torrent URLs, one per line"
        placeholder.font = textView.font
        placeholder.adjustsFontForContentSizeCategory = true
        placeholder.textColor = .placeholderText
        placeholder.numberOfLines = 0
        placeholder.isAccessibilityElement = false
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        textView.addSubview(placeholder)
        NSLayoutConstraint.activate([
            placeholder.topAnchor.constraint(equalTo: textView.frameLayoutGuide.topAnchor, constant: 14),
            placeholder.leadingAnchor.constraint(equalTo: textView.frameLayoutGuide.leadingAnchor, constant: 15),
            placeholder.trailingAnchor.constraint(equalTo: textView.frameLayoutGuide.trailingAnchor, constant: -15),
        ])
    }

    private func sourceButton(_ title: String, _ symbol: String, action: @escaping @MainActor () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.gray()
        configuration.title = title
        configuration.image = UIImage(systemName: symbol)
        configuration.imagePadding = 7
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .medium
        return UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
    }

    private func makeOptionsCard() -> UIView {
        let switches = [
            ("Add stopped", "pause", stoppedSwitch),
            ("Download in order", "list.number", sequentialSwitch),
            ("Skip hash check", "checkmark.shield", skipCheckSwitch),
        ].map { title, symbol, control in
            control.onTintColor = Theme.accent
            control.accessibilityLabel = title
            return FormViews.row(symbol: symbol, content: [FormViews.label(title), control])
        }

        categoryButton.showsMenuAsPrimaryAction = true
        categoryButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] completion in
            completion(self?.categoryActions() ?? [])
        }])
        categoryButton.setContentHuggingPriority(.required, for: .horizontal)
        renderCategory()
        let categoryRow = FormViews.row(symbol: "tag", content: [FormViews.label("Category"), categoryButton])

        let pathRow = FormViews.row(symbol: "folder", content: [FormViews.field(savePathField, placeholder: "Default folder")])
        savePathField.accessibilityLabel = "Save path"
        savePathField.returnKeyType = .done
        savePathField.addAction(UIAction { _ in }, for: .editingDidEndOnExit)

        return FormViews.card(switches + [categoryRow, pathRow])
    }

    private func categoryActions() -> [UIAction] {
        ([""] + store.categories).map { name in
            UIAction(title: name.isEmpty ? "None" : name, state: name == category ? .on : .off) { [weak self] _ in
                self?.category = name
                self?.renderCategory()
            }
        }
    }

    private func renderCategory() {
        categoryButton.configuration?.title = category.isEmpty ? "None" : category
        categoryButton.configuration?.image = UIImage(systemName: "chevron.up.chevron.down")
        categoryButton.configuration?.imagePlacement = .trailing
        categoryButton.configuration?.imagePadding = 6
    }

    private func renderAttachments() {
        attachmentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        attachmentStack.isHidden = attachments.isEmpty
        for (index, attachment) in attachments.enumerated() {
            var configuration = UIButton.Configuration.plain()
            configuration.image = UIImage(systemName: "xmark.circle.fill")
            configuration.baseForegroundColor = .secondaryLabel
            let remove = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
                self?.attachments.remove(at: index)
                self?.renderAttachments()
                self?.updateAddButton()
            })
            remove.accessibilityLabel = "Remove \(attachment.filename)"
            remove.setContentHuggingPriority(.required, for: .horizontal)
            remove.setContentCompressionResistancePriority(.required, for: .horizontal)
            attachmentStack.addArrangedSubview(FormViews.card([
                FormViews.row(symbol: "doc.fill", content: [FormViews.label(attachment.filename), remove]),
            ]))
        }
    }

    private var links: [String] {
        textView.text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func append(links incoming: [String]) {
        let added = incoming.filter { !links.contains($0) }
        guard !added.isEmpty else { return }
        textView.text = (links + added).joined(separator: "\n")
        placeholder.isHidden = true
    }

    private func paste() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            ToastView.show("Nothing to paste", symbol: "clipboard", in: view)
            return
        }
        append(links: text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        updateAddButton()
    }

    private func chooseFile() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [IncomingTorrent.fileType], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = self
        present(picker, animated: true)
    }

    private func loadDefaultSavePath() {
        Task { [weak self] in
            guard let self,
                  let preferences = try? await store.api.decode(ServerPreferences.self, from: .preferences),
                  !preferences.savePath.isEmpty
            else { return }
            savePathField.placeholder = preferences.savePath
        }
    }

    private func updateAddButton() {
        let hasSomething = !links.isEmpty || !attachments.isEmpty
        addButton.isEnabled = hasSomething && !isSubmitting
        isModalInPresentation = hasSomething
    }

    private func submit() {
        view.endEditing(true)
        let submission = AddSubmission(
            links: links,
            attachments: attachments,
            savePath: (savePathField.text ?? "").trimmingCharacters(in: .whitespaces),
            category: category,
            startStopped: stoppedSwitch.isOn,
            skipHashCheck: skipCheckSwitch.isOn,
            sequential: sequentialSwitch.isOn
        )
        isSubmitting = true
        updateAddButton()
        Task { [weak self] in
            guard let self else { return }
            do {
                let count = try await store.add(submission)
                let presenter = presentingViewController?.view
                dismiss(animated: true)
                if let presenter {
                    ToastView.show(count == 1 ? "Torrent added" : "\(count) torrents added", in: presenter)
                }
            } catch {
                isSubmitting = false
                updateAddButton()
                presentError(error, title: "Couldn't add")
            }
        }
    }
}

extension AddTorrentViewController: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        placeholder.isHidden = !textView.text.isEmpty
        updateAddButton()
    }
}

extension AddTorrentViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        accept(IncomingTorrent(urls: urls))
    }
}
