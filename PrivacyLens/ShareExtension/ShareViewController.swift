import UIKit

private final class ShareCounter {
    var saved = 0
    var rejected = 0
}

final class ShareViewController: UIViewController {
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let doneButton = UIButton(type: .system)
    private var didStart = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        buildUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !didStart {
            didStart = true
            startImport()
        }
    }

    private func buildUI() {
        titleLabel.text = "PrivacyLens"
        titleLabel.font = .preferredFont(forTextStyle: .title3)
        titleLabel.textAlignment = .center

        detailLabel.text = "Preparing your report…"
        detailLabel.font = .preferredFont(forTextStyle: .subheadline)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        detailLabel.textAlignment = .center

        spinner.hidesWhenStopped = true

        doneButton.setTitle("Done", for: .normal)
        doneButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)
        doneButton.isHidden = true

        let stack = UIStackView(arrangedSubviews: [titleLabel, spinner, detailLabel, doneButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            doneButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    private func startImport() {
        spinner.startAnimating()

        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty else {
            finish(message: "No file was shared. Share a .ndjson file from the Files app.", success: false)
            return
        }
        guard ShareInbox.containerURL() != nil else {
            finish(message: "This copy of PrivacyLens cannot use the shared folder. Save the file to Files, then import it on the Reports tab.", success: false)
            return
        }

        let counter = ShareCounter()
        let lock = NSLock()
        let group = DispatchGroup()
        let allowedExtensions: Set<String> = ["ndjson", "jsonl", "json", "txt"]
        let stamp = Int(Date().timeIntervalSince1970)

        for (index, provider) in providers.enumerated() {
            let typeId = provider.registeredTypeIdentifiers.first ?? "public.data"
            group.enter()
            provider.loadFileRepresentation(forTypeIdentifier: typeId) { url, _ in
                defer { group.leave() }
                guard let url else { return }
                let ext = url.pathExtension.lowercased()
                guard ext.isEmpty || allowedExtensions.contains(ext) else {
                    lock.lock(); counter.rejected += 1; lock.unlock()
                    return
                }
                let base = url.deletingPathExtension().lastPathComponent
                let rawName = "\(base.isEmpty ? "Shared" : base)-\(stamp)-\(index).ndjson"
                if ShareInbox.storePending(from: url, fileName: rawName) {
                    lock.lock(); counter.saved += 1; lock.unlock()
                } else {
                    lock.lock(); counter.rejected += 1; lock.unlock()
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            lock.lock()
            let saved = counter.saved
            let rejected = counter.rejected
            lock.unlock()
            if saved > 0 {
                self?.finish(message: "Report ready. PrivacyLens will import “\(saved == 1 ? "this file" : "these files")” when you open the app.", success: true)
            } else if rejected > 0 {
                self?.finish(message: "Only App Privacy Report files (.ndjson) can be opened in PrivacyLens.", success: false)
            } else {
                self?.finish(message: "Could not read the shared file. Try again or import it from the Reports tab.", success: false)
            }
        }
    }

    private func finish(message: String, success: Bool) {
        spinner.stopAnimating()
        detailLabel.text = message
        doneButton.isHidden = false
        if success {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.doneTapped()
            }
        }
    }

    @objc private func doneTapped() {
        extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }
}
