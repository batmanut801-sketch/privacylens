import SwiftUI

struct CompareView: View {
    @EnvironmentObject var store: ReportStore
    @State private var mode = 0
    @State private var baselineId: UUID? = nil
    @State private var currentId: UUID? = nil
    @State private var timeReportId: UUID? = nil
    @State private var baseStart = Date()
    @State private var baseEnd = Date()
    @State private var compStart = Date()
    @State private var compEnd = Date()
    @State private var didInit = false

    var body: some View {
        let result = computeResult()
        List {
            Section {
                Picker("Compare", selection: $mode) {
                    Text("Two reports").tag(0)
                    Text("Two time ranges").tag(1)
                }
                .pickerStyle(.segmented)

                if store.reports.isEmpty {
                    Text("Import at least one report first.")
                        .foregroundStyle(.secondary)
                } else if mode == 0 {
                    Picker("Baseline (earlier)", selection: $baselineId) {
                        ForEach(store.reportsNewestFirst) { report in
                            Text(report.name).tag(Optional(report.id))
                        }
                    }
                    Picker("Compare (later)", selection: $currentId) {
                        ForEach(store.reportsNewestFirst) { report in
                            Text(report.name).tag(Optional(report.id))
                        }
                    }
                } else {
                    Picker("Report", selection: $timeReportId) {
                        ForEach(store.reportsNewestFirst) { report in
                            Text(report.name).tag(Optional(report.id))
                        }
                    }
                    DatePicker("Baseline from", selection: $baseStart, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("Baseline to", selection: $baseEnd, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("Compare from", selection: $compStart, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("Compare to", selection: $compEnd, displayedComponents: [.date, .hourAndMinute])
                }
            } header: {
                Text("Comparison")
            }

            if let result {
                Section {
                    LabeledContent("New sensors or permissions", value: "\(result.newCategoryCount)")
                    LabeledContent("New domains", value: "\(result.newDomainCount)")
                    LabeledContent("New tracking domains", value: "\(result.newTrackerCount)")
                    LabeledContent("Activity spikes", value: "\(result.spikeCount)")
                } header: {
                    Text("What changed")
                } footer: {
                    if !result.note.isEmpty { Text(result.note) }
                }

                if result.flagged.isEmpty {
                    Section {
                        EmptyStateView(
                            title: "No meaningful changes",
                            message: "No new sensors, new domains, new tracking domains or big activity spikes were found between these two points.",
                            systemImage: "checkmark.circle"
                        )
                    }
                } else {
                    ForEach(result.flagged) { diff in
                        Section {
                            DiffDetailView(diff: diff)
                        }
                    }
                }
            }
        }
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !didInit {
                didInit = true
                initState()
            }
        }
        .onChange(of: mode) { _, newValue in
            if newValue == 1 && timeReportId == nil { initTimeState() }
        }
    }

    private func initState() {
        let sorted = store.reportsNewestFirst
        currentId = sorted.first?.id
        baselineId = sorted.count > 1 ? sorted[1].id : sorted.first?.id
        initTimeState()
    }

    private func initTimeState() {
        let newest = store.reportsNewestFirst.first
        timeReportId = newest?.id
        guard let report = newest else { return }
        let start = report.startDate ?? Date()
        let end = report.endDate ?? Date()
        compEnd = end
        compStart = Calendar.current.startOfDay(for: end)
        baseEnd = compStart.addingTimeInterval(-60)
        baseStart = Calendar.current.startOfDay(for: baseEnd)
        if baseEnd <= baseStart {
            baseEnd = compStart
            baseStart = max(start, compStart.addingTimeInterval(-3600))
        }
    }

    private func computeResult() -> ComparisonResult? {
        guard !store.reports.isEmpty else { return nil }
        if mode == 0 {
            let sorted = store.reportsNewestFirst
            guard let baseline = sorted.first(where: { $0.id == baselineId }) ?? sorted.dropFirst().first ?? sorted.first,
                  let current = sorted.first(where: { $0.id == currentId }) ?? sorted.first else { return nil }
            var result = Analysis.compare(
                baseline: Analysis.snapshots(report: baseline),
                current: Analysis.snapshots(report: current)
            )
            result.note = "\(baseline.name) (baseline) → \(current.name)."
            return result
        }
        guard let report = store.reportsNewestFirst.first(where: { $0.id == timeReportId }) ?? store.reportsNewestFirst.first,
              baseEnd >= baseStart, compEnd >= compStart else { return nil }
        let baseline = Analysis.snapshots(report: report, from: baseStart, to: baseEnd.addingTimeInterval(59))
        let current = Analysis.snapshots(report: report, from: compStart, to: compEnd.addingTimeInterval(59))
        var result = Analysis.compare(baseline: baseline, current: current)
        result.note = "\(report.name): \(Fmt.shortDateTime.string(from: baseStart)) – \(Fmt.shortDateTime.string(from: baseEnd)) (baseline) → \(Fmt.shortDateTime.string(from: compStart)) – \(Fmt.shortDateTime.string(from: compEnd))."
        return result
    }
}
