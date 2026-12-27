import UIKit

final class ServerSetupViewController: UIViewController {
    var onConnected: ((ServerSession) -> Void)?

    private let addressField = UITextField()
    private let usernameField = UITextField()
    private let passwordField = UITextField()
    private let connectButton = UIButton(configuration: .filled())
    private let statusLabel = UILabel()
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let form = UIStackView(arrangedSubviews: [makeHeader(), makeFields(), connectButton, statusLabel, makeHint()])
        form.spacing = 16
        form.setCustomSpacing(28, after: form.arrangedSubviews[0])
        installScrollingForm(form)

        var configuration = UIButton.Configuration.filled()
        configuration.title = "Connect"
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .large
        configuration.baseForegroundColor = .white
        connectButton.configuration = configuration
        connectButton.addAction(UIAction { [weak self] _ in self?.connect() }, for: .touchUpInside)

        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.textColor = .systemRed
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
    }

    private func makeHeader() -> UIView {
        let icon = makeAppIcon()

        let title = UILabel()
        title.text = "Anvil"
        title.font = Theme.font(.largeTitle, weight: .heavy)
        title.textAlignment = .center

        let subtitle = UILabel()
        subtitle.text = "Your qBittorrent, in your pocket"
        subtitle.font = .preferredFont(forTextStyle: .subheadline)
        subtitle.textColor = .secondaryLabel
        subtitle.textAlignment = .center
        subtitle.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [icon, title, subtitle])
        stack.axis = .vertical
        stack.spacing = 8
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 32, leading: 0, bottom: 0, trailing: 0)
        return stack
    }

    private func makeAppIcon() -> UIView {
        let icon = UIImageView(image: UIImage(named: "AppIcon"))
        icon.layer.cornerRadius = 22
        icon.layer.cornerCurve = .continuous
        icon.clipsToBounds = true
        icon.translatesAutoresizingMaskIntoConstraints = false
        let holder = UIView()
        holder.addSubview(icon)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 96),
            icon.heightAnchor.constraint(equalToConstant: 96),
            icon.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            icon.topAnchor.constraint(equalTo: holder.topAnchor),
            icon.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
        ])
        return holder
    }

    private func makeFields() -> UIView {
        _ = FormViews.field(addressField, placeholder: "http://host:\(ServerBootstrap.defaultPort)")
        addressField.keyboardType = .URL
        addressField.textContentType = .URL
        addressField.text = ServerBootstrap.lastBaseURL()?.absoluteString
        addressField.accessibilityLabel = "Server address"
        addressField.returnKeyType = .next
        addressField.addAction(UIAction { [weak self] _ in self?.usernameField.becomeFirstResponder() }, for: .editingDidEndOnExit)

        _ = FormViews.field(usernameField, placeholder: "Username")
        usernameField.textContentType = .username
        usernameField.text = ServerBootstrap.lastUsername()
        usernameField.returnKeyType = .next
        usernameField.addAction(UIAction { [weak self] _ in self?.passwordField.becomeFirstResponder() }, for: .editingDidEndOnExit)

        _ = FormViews.field(passwordField, placeholder: "Password")
        passwordField.textContentType = .password
        passwordField.isSecureTextEntry = true
        passwordField.returnKeyType = .go
        passwordField.addAction(UIAction { [weak self] _ in self?.connect() }, for: .editingDidEndOnExit)

        return FormViews.card([
            FormViews.row(symbol: "network", content: [addressField]),
            FormViews.row(symbol: "person", content: [usernameField]),
            FormViews.row(symbol: "lock", content: [passwordField]),
        ])
    }

    private func makeHint() -> UIView {
        let label = UILabel()
        label.text = "Leave the username and password empty if your server skips sign-in for your network."
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }

    private func connect() {
        view.endEditing(true)
        guard let url = ServerBootstrap.address(from: addressField.text ?? "") else {
            return showStatus("Enter your server's address, for example 192.168.1.10:\(ServerBootstrap.defaultPort)")
        }
        let session = ServerSession(
            baseURL: url,
            username: (usernameField.text ?? "").trimmingCharacters(in: .whitespaces),
            password: passwordField.text ?? ""
        )
        setBusy(true)
        statusLabel.isHidden = true
        Task { [weak self] in
            guard let self else { return }
            defer { setBusy(false) }
            do {
                try await verify(session)
                ServerBootstrap.save(session)
                AppLogger.info("Connected to a server", .network)
                onConnected?(session)
            } catch APIError.badCredentials where session.password.isEmpty {
                showStatus("This server needs your username and password.")
            } catch {
                AppLogger.error("Connect failed: \(error.localizedDescription)", .network)
                showStatus(error.localizedDescription)
            }
        }
    }

    /// Asks for the server's version, which signs in when needed and proves it is qBittorrent.
    private func verify(_ session: ServerSession) async throws {
        let version = try await APIClient(session: session).string(.version)
        guard version.hasPrefix("v"), version.count < 32 else { throw APIError.unreadableResponse }
    }

    private func setBusy(_ busy: Bool) {
        connectButton.isEnabled = !busy
        connectButton.configuration?.showsActivityIndicator = busy
        connectButton.configuration?.title = busy ? "Connecting" : "Connect"
    }

    private func showStatus(_ text: String) {
        statusLabel.text = text
        statusLabel.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
