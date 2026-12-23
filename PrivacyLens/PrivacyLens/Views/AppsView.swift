import SwiftUI

struct AppsView: View {
    @EnvironmentObject var store: ReportStore
    @State private var query = ""
    @State private var categoryFilter: DomainCategory? = nil

    private var flaggedIds: Set<String> {
        guard let report = store.reviewReport() else { return [] }
        return Set(store.reviewDiffs(for: report).map { $0.bundleId })
    }

    private func filtered(_ apps: [AppRecord], query: String) -> [AppRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return apps }
        return apps.filter { app in
            app.displayName.lowercased().contains(needle)
                || app.bundleId.lowercased().contains(needle)
                || app.categories.contains { $0.lowercased().contains(needle) }
                || app.domains.contains { $0.domain.lowercased().contains(needle) }
        }
    }

    /// Number of apps that contact at least one domain in each category, for the filter chips.
    private func categoryCounts(_ input: [AppRecord]) -> [DomainCategory: Int] {
        var totals: [DomainCategory: Int] = [:]
        for app in input {
            var seen = Set<DomainCategory>()
            for record in app.domains { seen.insert(DomainClassifier.category(for: record)) }
            for category in seen { totals[category, default: 0] += 1 }
        }
        return totals
    }

    /// Apps that contact a domain in the chosen category, sorted by hits in that category.
    private func filterByCategory(_ input: [AppRecord], category: DomainCategory?) -> [AppRecord] {
        guard let category else { return input }
        var rows: [(app: AppRecord, hits: Int)] = []
        for app in input {
            var hits = 0
            var count = 0
            for record in app.domains where DomainClassifier.category(for: record) == category {
                count += 1
                hits += record.hits
            }
            if count > 0 {
                rows.append((app: app, hits: hits))
            }
        }
        rows.sort { a, b in
            if a.hits != b.hits { return a.hits > b.hits }
            return a.app.bundleId < b.app.bundleId
        }
        return rows.map { $0.app }
    }

    var body: some View {
        let allApps = filtered(Analysis.mergeReports(store.scopedReports), query: query)
        let shownApps = filterByCategory(allApps, category: categoryFilter)
        let flags = flaggedIds
        List {
            if store.reports.isEmpty {
                EmptyStateView(
                    title: "No reports yet",
                    message: "Import a report on the Reports tab first.",
                    systemImage: "square.grid.2x2"
                )
            } else {
                Section {
                    HStack {
                        Text("Scope")
                            .foregroundStyle(.secondary)
                        Spacer()
                        ReportScopePicker()
                    }
                }
                Section {
                    DomainCategoryFilterBar(
                        selection: $categoryFilter,
                        counts: categoryCounts(allApps),
                        total: allApps.count
                    )
                } footer: {
                    Text(DomainCategory.inferenceNote)
                }
                if shownApps.isEmpty {
                    Section {
                        EmptyStateView(
                            title: "No apps found",
                            message: categoryFilter == nil ? "Try another search." : "No app in this list contacted a \(categoryFilter?.title.lowercased() ?? "") domain. Choose All to see every app.",
                            systemImage: "magnifyingglass"
                        )
                    }
                } else {
                    Section {
                        ForEach(shownApps) { app in
                            NavigationLink {
                                AppDetailView(app: app)
                            } label: {
                                AppRow(app: app, flagged: flags.contains(app.bundleId))
                            }
                        }
                    } header: {
                        Text(categoryFilter.map { "\(shownApps.count) apps · \($0.title) domains" } ?? "\(shownApps.count) apps · sorted by activity")
                    }
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search apps")
        .navigationTitle("Apps")
    }
}

struct AppRow: View {
    let app: AppRecord
    let flagged: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(app.displayName)
                    .font(.headline)
                    .lineLimit(1)
                if flagged {
                    Image(systemName: "flag.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Flagged for review")
                }
                Spacer(minLength: 0)
            }
            if app.isKnownApp {
                Text(app.bundleId)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if !app.categories.isEmpty {
                CategoryChipGrid(categories: app.categories, counts: app.sensorTotals)
                    .padding(.vertical, 2)
            }
            let domainCategories = DomainClassifier.counts(for: app.domains)
            if !domainCategories.isEmpty {
                DomainCategoryBadgeGrid(items: domainCategories)
            }
            HStack(spacing: 12) {
                Label("\(app.domains.count) domains", systemImage: "globe")
                if !app.domains.isEmpty {
                    Label("\(app.totalHits.formatted()) hits", systemImage: "arrow.up.arrow.down")
                }
                if !app.trackerDomains.isEmpty {
                    Label("\(app.trackerDomains.count) trackers", systemImage: "exclamationmark.shield")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.vertical, 4)
    }
}

struct AppDetailView: View {
    let app: AppRecord
    @EnvironmentObject var copyCenter: CopyCenter
    @State private var expandedSites: Set<String> = []
    @State private var domainGroup = 1
    @State private var categoryFilter: DomainCategory? = nil

    var body: some View {
        let filteredDomains = DomainClassifier.sorted(app.domains, in: categoryFilter)
        let sites = Analysis.siteGroups(for: AppRecord(bundleId: app.bundleId, domains: filteredDomains))
        let timeline = Analysis.timeline(for: app)
        let maxWeight = timeline.map { $0.weight }.max() ?? 1
        let summary = DomainClassifier.counts(for: app.domains)

        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(app.displayName)
                        .font(.title2.bold())
                    Text(app.bundleId)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        Label("\(app.domains.count) domains", systemImage: "globe")
                        Label("\(app.totalHits.formatted()) hits", systemImage: "arrow.up.arrow.down")
                        if !app.trackerDomains.isEmpty {
                            Label("\(app.trackerDomains.count) tracking", systemImage: "exclamationmark.shield")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                if !summary.isEmpty {
                    DomainCategoryBadgeGrid(items: summary)
                }
            }

            Section("Sensors & permissions") {
                if app.sensorEvents.isEmpty {
                    Text("No sensor or permission access in this report.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(app.categories, id: \.self) { category in
                        SensorDetailRow(
                            category: category,
                            events: app.sensorEvents.filter { $0.category == category }.map { $0.date }
                        )
                    }
                }
            }

            Section {
                Picker("Group domains", selection: $domainGroup) {
                    Text("By site").tag(0)
                    Text("By category").tag(1)
                }
                .pickerStyle(.segmented)
                DomainCategoryFilterBar(
                    selection: $categoryFilter,
                    counts: DomainClassifier.countMap(for: app.domains),
                    total: app.domains.count
                )
                Text(DomainCategory.inferenceNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } header: {
                HStack(spacing: 8) {
                    Text("Domains")
                    Spacer(minLength: 4)
                    if !app.domains.isEmpty {
                        Button {
                            copyCenter.copy(
                                CopySupport.listText(app.domains.map { $0.domain }),
                                confirmation: "Copied all \(app.domains.count) domains"
                            )
                        } label: {
                            Label("Copy all", systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                        .textCase(nil)
                        .accessibilityLabel("Copy all domains")
                    }
                }
            }

            if app.domains.isEmpty {
                Section {
                    Text("No network activity in this report.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else if filteredDomains.isEmpty {
                Section {
                    Text("No domain in this category for this app.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else if domainGroup == 1 {
                ForEach(DomainCategory.allCases, id: \.self) { category in
                    let items = filteredDomains.filter { DomainClassifier.category(for: $0) == category }
                    if !items.isEmpty {
                        Section {
                            ForEach(items) { record in
                                DomainRow(record: record)
                            }
                        } header: {
                            HStack(spacing: 6) {
                                DomainCategoryBadge(category: category)
                                Spacer(minLength: 4)
                                Text("\(items.count) domain\(items.count == 1 ? "" : "s")")
                            }
                        }
                    }
                }
            } else {
                Section {
                    ForEach(sites) { group in
                        DisclosureGroup(
                            isExpanded: Binding(
                                get: { expandedSites.contains(group.site) },
                                set: { isOpen in
                                    if isOpen { expandedSites.insert(group.site) } else { expandedSites.remove(group.site) }
                                }
                            )
                        ) {
                            ForEach(group.domains) { record in
                                DomainRow(record: record, indented: true)
                            }
                        } label: {
                            SiteLabel(group: group)
                        }
                    }
                }
            }

            Section("Activity timeline") {
                if timeline.isEmpty {
                    Text("No dated activity in this report.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(timeline.prefix(14)) { day in
                        DayTimelineRow(day: day, maxWeight: maxWeight)
                    }
                }
            }
        }
        .navigationTitle(app.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SensorDetailRow: View {
    let category: String
    let events: [Date]
    @State private var showAll = false

    var body: some View {
        let daily = Analysis.dailyCounts(events)
        let shown = showAll ? daily : Array(daily.suffix(5))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: AccessCatalog.icon(for: category))
                    .foregroundStyle(.purple)
                    .frame(width: 22)
                Text(category)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 6)
                Text("\(events.count)×")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if !shown.isEmpty {
                Text(shown.map { "\(Fmt.weekdayDay.string(from: $0.day)): \($0.count)" }.joined(separator: "  ·  "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if daily.count > 5 {
                Button(showAll ? "Show fewer days" : "Show all \(daily.count) days") {
                    showAll.toggle()
                }
                .font(.caption)
            }
        }
        .padding(.vertical, 2)
    }
}

struct DayTimelineRow: View {
    let day: DayActivity
    let maxWeight: Int

    var body: some View {
        let ratio = maxWeight > 0 ? min(1, Double(day.weight) / Double(maxWeight)) : 0
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(Fmt.weekdayDay.string(from: day.day))
                    .font(.caption)
                    .frame(width: 90, alignment: .leading)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(uiColor: .tertiarySystemFill))
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(3, proxy.size.width * ratio))
                    }
                }
                .frame(height: 6)
                Text("\(day.networkHits.formatted()) hits")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Text("\(day.sensorEvents) sensor access\(day.sensorEvents == 1 ? "" : "es") · \(day.activityEvents) app activity event\(day.activityEvents == 1 ? "" : "s")")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.leading, 98)
        }
        .padding(.vertical, 2)
    }
}
