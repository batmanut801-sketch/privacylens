import SwiftUI
import UniformTypeIdentifiers

struct ReportsView: View {
    @EnvironmentObject var store: ReportStore
    @State private var showPicker = false
    @State private var showFolder = false

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.json, .plainText, .data]
        if let ndjson = UTType(filenameExtension: "ndjson") { types.insert(ndjson, at: 0) }
        if let jsonl = UTType(filenameExtension: "jsonl") { types.insert(jsonl, at: 1) }
        return types
    }

    var body: some View {
        List {
            Section {
                Button {
                    showPicker = true
                } label: {
                    Label("Import .ndjson from Files", systemImage: "square.and.arrow.down.on.square")
                }
                Button {
                    showFolder = true
                } label: {
                    Label("Import from PrivacyLens folder", systemImage: "folder")
                }
            } header: {
                Text("Import")
            } footer: {
                Text("Get the file from Settings > Privacy & Security > App Privacy Report. You can also drop .ndjson files into On My iPhone > PrivacyLens in the Files app, or share them straight to PrivacyLens.")
            }

            if store.reports.isEmpty {
                Section {
                    EmptyStateView(
                        title: "No reports yet",
                        message: "Import an App Privacy Report file to see what apps did on this iPhone.",
                        systemImage: "doc.text.magnifyingglass"
                    )
                }
            } else {
                Section {
                    ForEach(store.reportsNewestFirst) { report in
                        ReportRow(report: report)
                    }
                    .onDelete { offsets in
                        let list = store.reportsNewestFirst
                        for index in offsets where index < list.count {
                            store.delete(list[index])
                        }
                    }
                } header: {
                    Text("Import history (\(store.reports.count))")
                } footer: {
                    Text("Swipe left on a report to delete it. Imported reports are kept only on this iPhone.")
                }
            }
        }
        .navigationTitle("PrivacyLens")
        .overlay {
            if let progress = store.importProgress {
                ImportProgressOverlay(progress: progress, status: store.importStatus)
            }
        }
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: allowedTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                for url in urls { store.importFile(url: url) }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError {
                    store.alertMessage = error.localizedDescription
                }
            }
        }
        .sheet(isPresented: $showFolder) {
            AppFolderSheet()
        }
        .alert(
            "Import",
            isPresented: Binding(
                get: { store.alertMessage != nil },
                set: { if !$0 { store.alertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.alertMessage = nil }
        } message: {
            Text(store.alertMessage ?? "")
        }
    }
}

struct ReportRow: View {
    let report: PrivacyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(report.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text("\(report.apps.count) apps")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(report.dateRangeText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Label("\(report.sensorsUsed) sensors", systemImage: "dot.radiowaves.left.and.right")
                Label("\(report.uniqueDomains.count) domains", systemImage: "globe")
                if !report.trackingDomains.isEmpty {
                    Label("\(report.trackingDomains.count) trackers", systemImage: "exclamationmark.shield")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Text("Imported \(Fmt.shortDateTime.string(from: report.importedAt)) · \(report.parsedLines) records\(report.skippedLines > 0 ? " · \(report.skippedLines) skipped" : "")")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}

struct AppFolderSheet: View {
    @EnvironmentObject var store: ReportStore
    @Environment(\.dismiss) private var dismiss
    @State private var files: [URL] = []

    var body: some View {
        NavigationStack {
            List {
                if files.isEmpty {
                    EmptyStateView(
                        title: "No files found",
                        message: "In the Files app, open On My iPhone > PrivacyLens and copy your .ndjson file there. Then come back to this screen.",
                        systemImage: "folder.badge.plus"
                    )
                } else {
                    ForEach(files, id: \.self) { url in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Text(fileSizeText(url))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 6)
                            Button("Import") {
                                store.importFile(
                                    url: url,
                                    name: url.deletingPathExtension().lastPathComponent,
                                    deleteAfterRead: false,
                                    needsSecurityScope: false
                                )
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }
            .navigationTitle("PrivacyLens folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear { files = store.filesInAppFolder() }
        }
    }

    private func fileSizeText(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}
