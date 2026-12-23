import UIKit

private final class ShareCounter {
    var saved = 0
    var rejected = 0
    var failed = 0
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
            finish(message: "No file was shared. Share the App Privacy Report file from Settings or Files.", success: false)
            return
        }
        guard ShareInbox.containerURL() != nil else {
            finish(message: "This copy of PrivacyLens cannot use the shared folder. Save the file to Files, then import it on the Reports tab.", success: false)
            return
        }

        let counter = ShareCounter()
        let lock = NSLock()
        let group = DispatchGroup()
        let stamp = Int(Date().timeIntervalSince1970)

        for (index, provider) in providers.enumerated() {
            group.enter()
            loadFile(from: provider) { url in
                defer { group.leave() }
                guard let url else {
                    lock.lock(); counter.failed += 1; lock.unlock()
                    return
                }
                guard Self.looksLikeReport(url) else {
                    lock.lock(); counter.rejected += 1; lock.unlock()
                    return
                }
                let base = url.deletingPathExtension().lastPathComponent
                let rawName = "\(base.isEmpty ? "Shared" : base)-\(stamp)-\(index).ndjson"
                if ShareInbox.storePending(from: url, fileName: rawName) {
                    lock.lock(); counter.saved += 1; lock.unlock()
                } else {
                    lock.lock(); counter.failed += 1; lock.unlock()
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            lock.lock()
            let saved = counter.saved
            let rejected = counter.rejected
            let failed = counter.failed
            lock.unlock()
            if saved > 0 {
                self?.finish(message: "Report ready. PrivacyLens will import “\(saved == 1 ? "this file" : "these files")” when you open the app.", success: true)
            } else if rejected > 0 {
                self?.finish(message: "That file does not look like an App Privacy Report. Share the export file from Settings > Privacy & Security > App Privacy Report (it contains JSON lines).", success: false)
            } else if failed > 0 {
                self?.finish(message: "Could not read the shared file. Try again, or import it from the Reports tab.", success: false)
            } else {
                self?.finish(message: "No file was shared. Share the App Privacy Report file from Settings or Files.", success: false)
            }
        }
    }

    /// Loads any shared file. Tries the provider's own type identifiers first, then public.data.
    private func loadFile(from provider: NSItemProvider, completion: @escaping (URL?) -> Void) {
        var identifiers = provider.registeredTypeIdentifiers.filter { $0 != "public.item" }
        if identifiers.isEmpty { identifiers = ["public.data"] }
        load(provider: provider, identifiers: Array(identifiers.prefix(4)), completion: completion)
    }

    private func load(provider: NSItemProvider, identifiers: [String], completion: @escaping (URL?) -> Void) {
        guard let first = identifiers.first else {
            completion(nil)
            return
        }
        provider.loadFileRepresentation(forTypeIdentifier: first) { [weak self] url, _ in
            if let url {
                completion(url)
            } else if identifiers.count > 1 {
                self?.load(provider: provider, identifiers: Array(identifiers.dropFirst()), completion: completion)
            } else {
                completion(nil)
            }
        }
    }

    /// Accepts .ndjson/.jsonl/.json files of any type, and any other file whose content starts like JSON.
    private static func looksLikeReport(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ["ndjson", "jsonl", "json"].contains(ext) { return true }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: 4096)) ?? Data()
        guard var text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return false
        }
        while let first = text.unicodeScalars.first, CharacterSet.whitespacesAndNewlines.contains(first) || first == "\u{FEFF}" {
            text.removeFirst()
        }
        return text.hasPrefix("{") || text.hasPrefix("[")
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
