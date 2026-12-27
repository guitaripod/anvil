import UIKit

final class ServerSetupViewController: UIViewController {
    var onConnected: ((ServerSession) -> Void)?

    private let addressField = UITextField()
    private let usernameField = UITextField()
    private let passwordField = UITextField()
    private let connectButton = UIButton(configuration: .filled())
    private let statusLabel = UILabel()
    private let finder = ServerFinderView()
    private var search: Task<Void, Never>?
    private var found: [FoundServer] = []
    private var connectsAutomatically: Bool

    init(connectsAutomatically: Bool) {
        self.connectsAutomatically = connectsAutomatically
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let form = UIStackView(arrangedSubviews: [makeHeader(), finder, makeFields(), connectButton, statusLabel, makeHint()])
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

        finder.onPick = { [weak self] server in self?.pick(server) }
        finder.onSearchAgain = { [weak self] in self?.searchTailnet() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(searchIfNothingFound),
            name: UIApplication.didBecomeActiveNotification, object: nil
        )
        searchTailnet()
    }

    @objc private func searchIfNothingFound() {
        if found.isEmpty, search == nil { searchTailnet() }
    }

    /// Looks for servers and, unless the person just signed out or started typing, connects to the first open one.
    private func searchTailnet() {
        search?.cancel()
        finder.showSearching()
        search = Task { [weak self] in
            let servers = await ServerFinder.search(ServerFinder.candidates(remembered: ServerBootstrap.lastBaseURL()))
            guard let self, !Task.isCancelled else { return }
            search = nil
            found = servers
            finder.show(servers, onTailnet: ServerFinder.isOnTailnet)
            AppLogger.info("Tailnet search found \(servers.count) server(s)", .network)
            let typing = [addressField, usernameField, passwordField].contains(where: \.isFirstResponder)
            if connectsAutomatically, !typing, let open = servers.first, !open.needsPassword { pick(open) }
        }
    }

    private func pick(_ server: FoundServer) {
        connectsAutomatically = false
        addressField.text = server.url.absoluteString
        if server.needsPassword, (passwordField.text ?? "").isEmpty {
            showStatus("Enter the username and password for \(server.name).")
            usernameField.becomeFirstResponder()
        } else {
            connect()
        }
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
