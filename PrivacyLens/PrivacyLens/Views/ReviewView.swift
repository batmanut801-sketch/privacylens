import SwiftUI

struct ReviewView: View {
    @EnvironmentObject var store: ReportStore
    @State private var hideHandled = false

    private func visibleDiffs(report: PrivacyReport, diffs: [AppDiff]) -> [AppDiff] {
        guard hideHandled else { return diffs }
        return diffs.filter { store.status(for: $0.bundleId, reportId: report.id) == nil }
    }

    var body: some View {
        let report = store.reviewReport()
        let diffs = report.map { store.reviewDiffs(for: $0) } ?? []

        List {
            if store.reports.isEmpty {
                Section {
                    EmptyStateView(
                        title: "No reports yet",
                        message: "Import a report on the Reports tab.",
                        systemImage: "checklist"
                    )
                }
            } else if let report {
                let shown = visibleDiffs(report: report, diffs: diffs)
                Section {
                    HStack {
                        Text("Reviewing")
                            .foregroundStyle(.secondary)
                        Spacer()
                        ReportScopePicker()
                    }
                    if let previous = store.previousReport(before: report) {
                        Text("Changes in \(report.name) since \(previous.name).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(report.name) is the first report. Import a newer report to see changes. Apps are flagged only for a new sensor or permission, a new domain, a new tracking domain, or a big activity spike since the previous report.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("Hide reviewed and ignored", isOn: $hideHandled)
                } header: {
                    Text("Apps to review (\(diffs.count))")
                }

                if !diffs.isEmpty && shown.isEmpty {
                    Section {
                        EmptyStateView(
                            title: "All caught up",
                            message: "Every flagged app is marked Reviewed or Ignored for this report.",
                            systemImage: "checkmark.seal"
                        )
                    }
                }

                ForEach(shown) { diff in
                    let status = store.status(for: diff.bundleId, reportId: report.id)
                    Section {
                        DiffDetailView(diff: diff)
                        HStack(spacing: 8) {
                            Button {
                                store.mark(diff.bundleId, status: "reviewed", for: report.id)
                            } label: {
                                Label(status == "reviewed" ? "Reviewed" : "Mark Reviewed", systemImage: status == "reviewed" ? "checkmark.circle.fill" : "checkmark.circle")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.green)
                            .controlSize(.small)

                            Button {
                                store.mark(diff.bundleId, status: "ignored", for: report.id)
                            } label: {
                                Label(status == "ignored" ? "Ignored" : "Ignore", systemImage: status == "ignored" ? "eye.slash.fill" : "eye.slash")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.gray)
                            .controlSize(.small)

                            Spacer(minLength: 0)
                        }
                        if status != nil {
                            Button("Reset mark") {
                                store.mark(diff.bundleId, status: nil, for: report.id)
                            }
                            .font(.caption)
                        }
                    } footer: {
                        if let status {
                            Text(status == "reviewed" ? "Marked Reviewed for this report." : "Marked Ignored for this report.")
                        }
                    }
                }
            }
        }
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
    }
}
