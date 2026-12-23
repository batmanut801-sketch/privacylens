import SwiftUI

struct StatCard: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                    .frame(width: 18)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 38))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 12)
    }
}

struct TrackerBadge: View {
    var body: some View {
        Text("Tracker")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.orange.opacity(0.18), in: Capsule())
            .foregroundStyle(.orange)
    }
}

struct IPBadge: View {
    var body: some View {
        Text("IP")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.purple.opacity(0.15), in: Capsule())
            .foregroundStyle(.purple)
    }
}

struct CategoryChip: View {
    let category: String
    var count: Int? = nil

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: AccessCatalog.icon(for: category))
                .font(.caption2)
            Text(count.map { "\(category) \($0)" } ?? category)
                .font(.caption2)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.accentColor.opacity(0.12), in: Capsule())
    }
}

struct CategoryChipGrid: View {
    let categories: [String]
    var counts: [String: Int]? = nil

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 6, alignment: .leading)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(categories, id: \.self) { category in
                CategoryChip(category: category, count: counts?[category])
            }
        }
    }
}

struct ReportScopePicker: View {
    @EnvironmentObject var store: ReportStore

    var body: some View {
        Picker("Report", selection: $store.selectedReportId) {
            Text("All reports").tag(UUID?.none)
            ForEach(store.reportsNewestFirst) { report in
                Text(report.name).tag(Optional(report.id))
            }
        }
        .pickerStyle(.menu)
    }
}

struct ImportProgressOverlay: View {
    let progress: Double
    let status: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: max(0, min(1, progress)))
                    .progressViewStyle(.linear)
                Text(status.isEmpty ? "Importing…" : status)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                Text("\(Int((max(0, min(1, progress)) * 100).rounded()))%")
                    .font(.title3.bold())
                    .monospacedDigit()
            }
            .padding(20)
            .frame(maxWidth: 300)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

struct DomainRow: View {
    let record: DomainRecord
    var indented: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(record.domain)
                    .font(.subheadline)
                    .lineLimit(1)
                if record.isTracker { TrackerBadge() }
                if record.isIPAddress { IPBadge() }
                Spacer(minLength: 4)
                Text("\(record.hits.formatted()) hits")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if let ip = record.ipAddresses.first {
                Text(ip)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let url = record.urls.first {
                Text(url)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let context = record.context, !context.isEmpty {
                Text("via \(context)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if record.nonAppHitCount > 0 {
                Text("\(record.nonAppHitCount.formatted()) non-app (background) hits")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.leading, indented ? 8 : 0)
    }
}

struct SiteLabel: View {
    let group: SiteGroup

    var body: some View {
        HStack(spacing: 6) {
            Text(group.site)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            if group.isIP { IPBadge() }
            if group.trackerCount > 0 { TrackerBadge() }
            Spacer(minLength: 4)
            Text("\(group.domains.count) · \(group.hits.formatted())")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

struct DiffLine: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct DiffDetailView: View {
    let diff: AppDiff

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(diff.displayName)
                    .font(.headline)
                    .lineLimit(1)
                if diff.isNewApp {
                    Text("New app")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.15), in: Capsule())
                        .foregroundStyle(.blue)
                }
                Spacer(minLength: 0)
            }
            if diff.isKnownApp {
                Text(diff.bundleId)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if !diff.newCategories.isEmpty {
                DiffLine(
                    icon: "hand.raised",
                    tint: .purple,
                    title: "New sensors or permissions",
                    detail: diff.newCategories.joined(separator: ", ")
                )
            }
            if !diff.newTrackerDomains.isEmpty {
                DiffLine(
                    icon: "exclamationmark.shield",
                    tint: .orange,
                    title: "New tracking domains (\(diff.newTrackerDomains.count))",
                    detail: listText(diff.newTrackerDomains)
                )
            }
            if !diff.newDomains.isEmpty {
                DiffLine(
                    icon: "globe",
                    tint: .teal,
                    title: "New domains (\(diff.newDomains.count))",
                    detail: listText(diff.newDomains)
                )
            }
            if diff.spike {
                DiffLine(
                    icon: "chart.line.uptrend.xyaxis",
                    tint: .red,
                    title: "Activity spike",
                    detail: "\(diff.previousHits.formatted()) → \(diff.currentHits.formatted()) network hits"
                )
            }
        }
        .padding(.vertical, 2)
    }

    private func listText(_ items: [String]) -> String {
        let shown = items.prefix(8).joined(separator: ", ")
        return items.count > 8 ? shown + ", …" : shown
    }
}
