import SwiftUI

struct TimeView: View {
    @EnvironmentObject var store: ReportStore
    @State private var reportId: UUID? = nil
    @State private var mode = 0
    @State private var dayKey = ""
    @State private var rangeStart = Date()
    @State private var rangeEnd = Date()
    @State private var didInit = false

    private var report: PrivacyReport? {
        if let id = reportId, let found = store.reports.first(where: { $0.id == id }) { return found }
        return store.reportsNewestFirst.first
    }

    private var days: [Date] {
        guard let report else { return [] }
        return Analysis.days(in: report)
    }

    var body: some View {
        List {
            Section {
                if store.reports.isEmpty {
                    Text("Import a report first.")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Report", selection: Binding(
                        get: { reportId ?? report?.id },
                        set: { newValue in
                            reportId = newValue
                            syncDay()
                        }
                    )) {
                        ForEach(store.reportsNewestFirst) { item in
                            Text(item.name).tag(Optional(item.id))
                        }
                    }
                    Picker("Window", selection: $mode) {
                        Text("Day").tag(0)
                        Text("Hour range").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _, newValue in
                        if newValue == 0, let date = Fmt.dateFromDayKey(dayKey) { setDay(date) }
                    }
                    if mode == 0 {
                        Picker("Day", selection: $dayKey) {
                            ForEach(days, id: \.self) { date in
                                Text(Fmt.mediumDate.string(from: date)).tag(Fmt.dayKey(date))
                            }
                        }
                        .onChange(of: dayKey) { _, newKey in
                            if let date = Fmt.dateFromDayKey(newKey) { setDay(date) }
                        }
                    } else {
                        DatePicker("From", selection: $rangeStart, displayedComponents: [.date, .hourAndMinute])
                        DatePicker("To", selection: $rangeEnd, displayedComponents: [.date, .hourAndMinute])
                    }
                }
            } header: {
                Text("Window")
            }

            if let report, let window = currentWindow() {
                let apps = Analysis.window(in: report, from: window.start, to: window.end)
                Section("In this window") {
                    if apps.isEmpty {
                        Text("No activity recorded in this window.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        LabeledContent("Apps active", value: "\(apps.count)")
                        LabeledContent("Sensors touched", value: "\(Set(apps.flatMap { $0.categoryCounts.keys }).count)")
                        LabeledContent("Domains contacted", value: "\(Set(apps.flatMap { $0.domains.map { $0.domain } }).count)")
                    }
                }
                ForEach(apps) { app in
                    Section(app.displayName) {
                        if !app.categoryCounts.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Sensors touched")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                CategoryChipGrid(categories: app.categoryCounts.keys.sorted(), counts: app.categoryCounts)
                            }
                        }
                        ForEach(app.domains) { record in
                            DomainRow(record: record)
                        }
                        if app.categoryCounts.isEmpty && app.domains.isEmpty {
                            Text("\(app.activityEvents) app activity event\(app.activityEvents == 1 ? "" : "s")")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Time")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !didInit {
                didInit = true
                initState()
            }
        }
    }

    private func initState() {
        reportId = store.reportsNewestFirst.first?.id
        if let last = days.last {
            dayKey = Fmt.dayKey(last)
            setDay(last)
        } else {
            let today = Date()
            dayKey = Fmt.dayKey(today)
            setDay(today)
        }
    }

    private func syncDay() {
        if let date = Fmt.dateFromDayKey(dayKey) {
            setDay(date)
        } else if let last = days.last {
            dayKey = Fmt.dayKey(last)
            setDay(last)
        }
    }

    private func setDay(_ date: Date) {
        let start = Calendar.current.startOfDay(for: date)
        rangeStart = start
        rangeEnd = start.addingTimeInterval(86399)
    }

    private func currentWindow() -> (start: Date, end: Date)? {
        if mode == 0 {
            guard let date = Fmt.dateFromDayKey(dayKey) else { return nil }
            let start = Calendar.current.startOfDay(for: date)
            return (start, start.addingTimeInterval(86399))
        }
        let low = min(rangeStart, rangeEnd)
        let high = max(rangeStart, rangeEnd).addingTimeInterval(59)
        return (low, high)
    }
}
