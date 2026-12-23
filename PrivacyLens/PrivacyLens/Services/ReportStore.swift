import Foundation
import SwiftUI

struct AppMark: Codable, Hashable {
    var bundleId: String
    var status: String
    var reportId: UUID?
    var updatedAt: Date
}

/// Small result of the last import, shown on the Reports screen.
struct ImportSummary: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var apps: Int
    var sensors: Int
    var domains: Int
    var trackingDomains: Int
    var records: Int
    var linesRead: Int
    var skipped: Int
    var ignored: Int
    var bytes: Int
    var finishedAt: Date
}

/// Builds the failure text with real numbers so a report file that does not import can be diagnosed.
func emptyReportMessage(name: String, parsed: ParsedReport, bytes: Int) -> String {
    var lines: [String] = []
    lines.append("No usable records were found in “\(name)”.”".replacingOccurrences(of: "”.”", with: "”."))
    lines.append("")
    lines.append("Lines read: \(parsed.totalLines)")
    lines.append("Lines parsed: \(parsed.parsedLines)")
    lines.append("Lines skipped: \(parsed.skippedLines)")
    lines.append("Unknown record types ignored: \(parsed.ignoredLines)")
    lines.append("File size: \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))")
    if let problem = parsed.firstLineError { lines.append("First problem: \(problem)") }
    if let preview = parsed.firstLinePreview { lines.append("First line starts with: \(preview)") }
    lines.append("")
    lines.append("Check that this is Apple's App Privacy Report export (.ndjson).")
    return lines.joined(separator: "\n")
}

@MainActor
final class ReportStore: ObservableObject {
    @Published var reports: [PrivacyReport] = []
    @Published var marks: [String: AppMark] = [:]
    @Published var selectedReportId: UUID? = nil
    @Published var importProgress: Double? = nil
    @Published var importStatus: String = ""
    @Published var alertMessage: String? = nil
    @Published var lastImport: ImportSummary? = nil

    private struct ImportJob {
        let stagedURL: URL
        let name: String
        let bytes: Int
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

    /// Temporary working copies of picked files, inside the app's own temp folder.
    static let stagingDirectory: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ImportStaging", isDirectory: true)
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

    /// Stages a picked (or shared, or app-folder) file right away, on the main thread, while the
    /// security-scoped access from the file picker is still held. The copy is parsed in the background.
    func importFile(url: URL, name: String? = nil, deleteAfterRead: Bool = false, needsSecurityScope: Bool = true) {
        let displayName = name ?? url.deletingPathExtension().lastPathComponent
        let scoped = needsSecurityScope ? url.startAccessingSecurityScopedResource() : false
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        var data: Data?
        var firstError: Error?
        for _ in 0..<2 {
            do {
                data = try Self.readData(from: url)
                break
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        guard let data else {
            let ns = firstError as NSError?
            let detail: String
            if let ns {
                detail = "\(ns.localizedDescription) (\(ns.domain) \(ns.code))"
            } else {
                detail = "Unknown error"
            }
            alertMessage = "Could not read “\(displayName)”.\n\nReason: \(detail)\n\nTry again. Or copy the file to On My iPhone > PrivacyLens in the Files app, then use Import from PrivacyLens folder."
            return
        }

        let stagedURL = Self.stagingDirectory.appendingPathComponent(UUID().uuidString + ".ndjson")
        do {
            try data.write(to: stagedURL, options: .atomic)
        } catch {
            let ns = error as NSError
            alertMessage = "Could not make a working copy of “\(displayName)”.\n\nReason: \(ns.localizedDescription) (\(ns.domain) \(ns.code))\n\nCheck free space on this iPhone and try again."
            return
        }
        if deleteAfterRead { ShareInbox.remove(url) }

        queue.append(ImportJob(stagedURL: stagedURL, name: displayName, bytes: data.count))
        startNextIfNeeded()
    }

    /// Reads a file with file coordination first (works for iCloud Drive and Files providers),
    /// then falls back to a plain read.
    private static func readData(from url: URL) throws -> Data {
        var coordinatedData: Data?
        var innerError: Error?
        var coordinationError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
            do {
                coordinatedData = try Data(contentsOf: readURL)
            } catch {
                innerError = error
            }
        }
        if let coordinatedData { return coordinatedData }
        if let innerError { throw innerError }
        if let coordinationError { throw coordinationError }
        return try Data(contentsOf: url)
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

    /// All files dropped into the PrivacyLens folder in the Files app (the app's Documents folder).
    /// No extension filter: the parser checks the content and reports what it found.
    func filesInAppFolder() -> [URL] {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return [] }
        let files = (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])) ?? []
        return files.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func startNextIfNeeded() {
        guard !isImporting, !queue.isEmpty else { return }
        let job = queue.removeFirst()
        isImporting = true
        importProgress = 0
        importStatus = "Reading “\(job.name)”…"

        Task.detached(priority: .userInitiated) { [weak self] in
            defer { try? FileManager.default.removeItem(at: job.stagedURL) }

            var data: Data?
            var readError: Error?
            for _ in 0..<2 {
                do {
                    data = try Data(contentsOf: job.stagedURL)
                    break
                } catch {
                    if readError == nil { readError = error }
                }
            }
            guard let data else {
                let ns = readError as NSError?
                let detail = ns.map { "\($0.localizedDescription) (\($0.domain) \($0.code))" } ?? "Unknown error"
                await self?.finishFailure("Could not read the working copy of “\(job.name)”.\n\nReason: \(detail)")
                return
            }

            let sizeKB = max(1, data.count / 1024)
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
                await self?.finishFailure(emptyReportMessage(name: job.name, parsed: parsed, bytes: data.count))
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
                await self?.finishSuccess(report, bytes: data.count)
            } catch {
                let ns = error as NSError
                await self?.finishFailure("Could not save the summary for “\(job.name)”.\n\nReason: \(ns.localizedDescription) (\(ns.domain) \(ns.code))")
            }
        }
    }

    private func finishSuccess(_ report: PrivacyReport, bytes: Int) {
        reports.append(report)
        reports.sort { $0.importedAt < $1.importedAt }
        lastImport = ImportSummary(
            name: report.name,
            apps: report.apps.count,
            sensors: report.apps.reduce(0) { $0 + $1.sensorEvents.count },
            domains: report.uniqueDomains.count,
            trackingDomains: report.trackingDomains.count,
            records: report.parsedLines,
            linesRead: report.totalLines,
            skipped: report.skippedLines,
            ignored: report.ignoredLines,
            bytes: bytes,
            finishedAt: Date()
        )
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
