import Foundation
import SwiftUI

struct AppMark: Codable, Hashable {
    var bundleId: String
    var status: String
    var reportId: UUID?
    var updatedAt: Date
}

@MainActor
final class ReportStore: ObservableObject {
    @Published var reports: [PrivacyReport] = []
    @Published var marks: [String: AppMark] = [:]
    @Published var selectedReportId: UUID? = nil
    @Published var importProgress: Double? = nil
    @Published var importStatus: String = ""
    @Published var alertMessage: String? = nil

    private struct ImportJob {
        let url: URL
        let name: String
        let deleteAfterRead: Bool
        let needsSecurityScope: Bool
    }

    private var queue: [ImportJob] = []
    private var isImporting = false

    // MARK: Storage

    static let baseDirectory: URL = {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("PrivacyLens", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let reportsDirectory: URL = {
        let dir = baseDirectory.appendingPathComponent("Reports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static var marksURL: URL {
        baseDirectory.appendingPathComponent("marks.json")
    }

    init() {
        load()
    }

    private func load() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: Self.reportsDirectory, includingPropertiesForKeys: nil)) ?? []
        var loaded: [PrivacyReport] = []
        for url in files where url.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: url),
               let report = try? JSONDecoder().decode(PrivacyReport.self, from: data) {
                loaded.append(report)
            }
        }
        reports = loaded.sorted { $0.importedAt < $1.importedAt }
        if let data = try? Data(contentsOf: Self.marksURL),
           let decoded = try? JSONDecoder().decode([String: AppMark].self, from: data) {
            marks = decoded
        }
    }

    private func persistMarks() {
        if let data = try? JSONEncoder().encode(marks) {
            try? data.write(to: Self.marksURL, options: .atomic)
        }
    }

    // MARK: Scopes

    var reportsNewestFirst: [PrivacyReport] {
        reports.sorted { $0.importedAt > $1.importedAt }
    }

    var selectedReport: PrivacyReport? {
        guard let id = selectedReportId else { return nil }
        return reports.first { $0.id == id }
    }

    /// Reports in the current scope. An empty selection means all reports.
    var scopedReports: [PrivacyReport] {
        if let report = selectedReport { return [report] }
        return reportsNewestFirst
    }

    // MARK: Delete

    func delete(_ report: PrivacyReport) {
        reports.removeAll { $0.id == report.id }
        try? FileManager.default.removeItem(at: Self.reportsDirectory.appendingPathComponent("\(report.id.uuidString).json"))
        if selectedReportId == report.id { selectedReportId = nil }
    }

    func deleteAllReportsAndMarks() {
        for report in reports {
            try? FileManager.default.removeItem(at: Self.reportsDirectory.appendingPathComponent("\(report.id.uuidString).json"))
        }
        reports = []
        selectedReportId = nil
        marks = [:]
        persistMarks()
    }

    // MARK: Import

    func importFile(url: URL, name: String? = nil, deleteAfterRead: Bool = false, needsSecurityScope: Bool = true) {
        let job = ImportJob(
            url: url,
            name: name ?? url.deletingPathExtension().lastPathComponent,
            deleteAfterRead: deleteAfterRead,
            needsSecurityScope: needsSecurityScope
        )
        queue.append(job)
        startNextIfNeeded()
    }

    /// Reports shared into PrivacyLens through the Share extension.
    func importPendingSharedFiles() {
        let files = ShareInbox.pendingFiles()
        for url in files {
            importFile(
                url: url,
                name: url.deletingPathExtension().lastPathComponent,
                deleteAfterRead: true,
                needsSecurityScope: false
            )
        }
    }

    /// Files dropped into the PrivacyLens folder in the Files app (the app's Documents folder).
    func filesInAppFolder() -> [URL] {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return [] }
        let files = (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])) ?? []
        let allowed: Set<String> = ["ndjson", "jsonl", "json", "txt"]
        return files
            .filter { allowed.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func startNextIfNeeded() {
        guard !isImporting, !queue.isEmpty else { return }
        let job = queue.removeFirst()
        isImporting = true
        importProgress = 0
        importStatus = "Reading \(job.name)…"

        Task.detached(priority: .userInitiated) { [weak self] in
            let scoped = job.needsSecurityScope ? job.url.startAccessingSecurityScopedResource() : false
            defer { if scoped { job.url.stopAccessingSecurityScopedResource() } }

            guard let data = try? Data(contentsOf: job.url) else {
                await self?.finishFailure("Could not read \(job.name).")
                return
            }
            if job.deleteAfterRead { ShareInbox.remove(job.url) }

            let sizeKB = data.count / 1024
            await MainActor.run {
                self?.importStatus = "Parsing \(sizeKB) KB on this iPhone…"
                self?.importProgress = 0.02
            }

            let parsed = NDJSONParser.parse(data: data) { fraction in
                Task { @MainActor [weak self] in
                    self?.importProgress = max(0.02, min(0.85, fraction * 0.85))
                }
            }

            await MainActor.run {
                self?.importStatus = "Saving summary…"
                self?.importProgress = 0.9
            }

            guard !parsed.apps.isEmpty else {
                await self?.finishFailure("No usable records were found in \(job.name). Check that it is an App Privacy Report .ndjson file.")
                return
            }

            let report = PrivacyReport(
                id: UUID(),
                name: job.name,
                importedAt: Date(),
                startDate: parsed.startDate,
                endDate: parsed.endDate,
                totalLines: parsed.totalLines,
                parsedLines: parsed.parsedLines,
                skippedLines: parsed.skippedLines,
                ignoredLines: parsed.ignoredLines,
                apps: parsed.apps
            )

            do {
                let encoded = try JSONEncoder().encode(report)
                let destination = Self.reportsDirectory.appendingPathComponent("\(report.id.uuidString).json")
                try encoded.write(to: destination, options: .atomic)
                await self?.finishSuccess(report)
            } catch {
                await self?.finishFailure("Could not save the summary for \(job.name).")
            }
        }
    }

    private func finishSuccess(_ report: PrivacyReport) {
        reports.append(report)
        reports.sort { $0.importedAt < $1.importedAt }
        importProgress = nil
        importStatus = ""
        isImporting = false
        startNextIfNeeded()
    }

    private func finishFailure(_ message: String) {
        importProgress = nil
        importStatus = ""
        isImporting = false
        alertMessage = message
        startNextIfNeeded()
    }

    // MARK: Review

    func previousReport(before report: PrivacyReport) -> PrivacyReport? {
        let sorted = reports.sorted { $0.importedAt < $1.importedAt }
        guard let index = sorted.firstIndex(where: { $0.id == report.id }), index > 0 else { return nil }
        return sorted[index - 1]
    }

    /// The report the Review screen looks at: the selected report, or the newest one.
    func reviewReport() -> PrivacyReport? {
        selectedReport ?? reportsNewestFirst.first
    }

    /// Meaningful changes in `report` since the previous report. The first report has no flags.
    func reviewDiffs(for report: PrivacyReport) -> [AppDiff] {
        guard let previous = previousReport(before: report) else { return [] }
        let baseline = Analysis.snapshots(report: previous)
        let current = Analysis.snapshots(report: report)
        return Analysis.compare(baseline: baseline, current: current).flagged
    }

    /// "reviewed", "ignored", or nil when the app is not marked for this report.
    func status(for bundleId: String, reportId: UUID) -> String? {
        guard let mark = marks[bundleId], mark.reportId == reportId else { return nil }
        return mark.status
    }

    func mark(_ bundleId: String, status: String?, for reportId: UUID) {
        if let status {
            marks[bundleId] = AppMark(bundleId: bundleId, status: status, reportId: reportId, updatedAt: Date())
        } else {
            marks.removeValue(forKey: bundleId)
        }
        persistMarks()
    }
}
