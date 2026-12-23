import SwiftUI
import UIKit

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

enum DomainCategoryStyle {
    static func color(_ category: DomainCategory) -> Color {
        switch category {
        case .ads: return .red
        case .attribution: return .purple
        case .affiliate: return .pink
        case .analytics: return .orange
        case .crash: return .brown
        case .social: return .blue
        case .content: return .teal
        case .other: return .gray
        }
    }
}

/// Small label for the domain category.
struct DomainCategoryBadge: View {
    let category: DomainCategory
    var count: Int? = nil

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: category.icon)
                .font(.caption2)
            Text(count.map { "\(category.title) \($0)" } ?? category.title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(DomainCategoryStyle.color(category).opacity(0.16), in: Capsule())
        .foregroundStyle(DomainCategoryStyle.color(category))
    }
}

/// Wrapping grid of category badges with counts, used on app rows and app detail.
struct DomainCategoryBadgeGrid: View {
    let items: [DomainCategoryCount]

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 6, alignment: .leading)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(items) { item in
                DomainCategoryBadge(category: item.category, count: item.count)
            }
        }
    }
}

/// Horizontal row of filter chips for domain categories. Shows the count next to each label.
struct DomainCategoryFilterBar: View {
    @Binding var selection: DomainCategory?
    var counts: [DomainCategory: Int] = [:]
    var total: Int? = nil

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(title: "All", category: nil, count: total)
                ForEach(DomainCategory.allCases, id: \.self) { category in
                    chip(title: category.title, category: category, count: counts[category])
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(title: String, category: DomainCategory?, count: Int?) -> some View {
        let isSelected = selection == category
        let tint = category.map { DomainCategoryStyle.color($0) } ?? Color.accentColor
        return Button {
            selection = category
        } label: {
            HStack(spacing: 4) {
                if let category {
                    Image(systemName: category.icon)
                        .font(.caption2)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(.caption2)
                        .monospacedDigit()
                        .opacity(0.8)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(isSelected ? tint.opacity(0.22) : Color(uiColor: .tertiarySystemFill), in: Capsule())
            .foregroundStyle(isSelected ? tint : Color.primary)
            .overlay(Capsule().stroke(isSelected ? tint.opacity(0.5) : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category?.title ?? "All categories")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

/// Copies text to the pasteboard and shows a short "Copied" toast.
final class CopyCenter: ObservableObject {
    @Published var message: String?
    private var hideWorkItem: DispatchWorkItem?

    func copy(_ text: String, confirmation: String = "Copied domain") {
        UIPasteboard.general.string = text
        LaunchLog.write("Copy: \(confirmation)")
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.2)) { self.message = confirmation }
            self.hideWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                withAnimation(.easeInOut(duration: 0.25)) { self?.message = nil }
            }
            self.hideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: item)
        }
    }
}

/// Short confirmation shown at the bottom of the screen after a copy.
struct CopyToast: View {
    @EnvironmentObject var copyCenter: CopyCenter

    var body: some View {
        if let message = copyCenter.message {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(message)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.secondary.opacity(0.25), lineWidth: 0.5))
            .shadow(radius: 4, y: 2)
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityLabel(message)
        }
    }
}

/// Small copy button for a domain name heading or a domain row.
struct CopyButton: View {
    let text: String
    var confirmation: String = "Copied domain"
    var label: String = "Copy domain"
    @EnvironmentObject var copyCenter: CopyCenter

    var body: some View {
        Button {
            copyCenter.copy(text, confirmation: confirmation)
        } label: {
            Image(systemName: "doc.on.doc")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

struct DomainRow: View {
    let record: DomainRecord
    var indented: Bool = false
    @EnvironmentObject var copyCenter: CopyCenter
    @State private var showDetail = false

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Button {
                showDetail = true
            } label: {
                rowContent
            }
            .buttonStyle(.plain)
            CopyButton(text: record.domain)
        }
        .padding(.leading, indented ? 8 : 0)
        .contextMenu {
            Button {
                copyCenter.copy(record.domain)
            } label: {
                Label("Copy domain", systemImage: "doc.on.doc")
            }
        }
        .sheet(isPresented: $showDetail) {
            DomainDetailView(record: record)
        }
    }

    private var rowContent: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(record.domain)
                    .font(.subheadline)
                    .lineLimit(1)
                DomainCategoryBadge(category: DomainClassifier.category(for: record))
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Shows one domain with its exact text and a copy button next to the heading.
struct DomainDetailView: View {
    let record: DomainRecord
    @EnvironmentObject var copyCenter: CopyCenter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let category = DomainClassifier.category(for: record)
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .center, spacing: 8) {
                        Text(record.domain)
                            .font(.title3.bold())
                            .textSelection(.enabled)
                        CopyButton(text: record.domain)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 6) {
                        DomainCategoryBadge(category: category)
                        if record.isIPAddress { IPBadge() }
                    }
                    Text(category.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(DomainCategory.inferenceNote)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if record.isTracker {
                        Text("Apple's export marks this domain as a tracker.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    LabeledContent("Category", value: category.title)
                    LabeledContent("Hits", value: record.hits.formatted())
                    if record.nonAppHitCount > 0 {
                        LabeledContent("Non-app (background) hits", value: record.nonAppHitCount.formatted())
                    }
                    if let first = record.firstSeen {
                        LabeledContent("First seen", value: Fmt.shortDateTime.string(from: first))
                    }
                    if let last = record.lastSeen {
                        LabeledContent("Last seen", value: Fmt.shortDateTime.string(from: last))
                    }
                }
                if !record.ipAddresses.isEmpty {
                    Section("IP addresses") {
                        ForEach(record.ipAddresses, id: \.self) { ip in
                            HStack(spacing: 6) {
                                Text(ip)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                CopyButton(text: ip, confirmation: "Copied IP address", label: "Copy IP address")
                            }
                            .contextMenu {
                                Button {
                                    copyCenter.copy(ip, confirmation: "Copied IP address")
                                } label: {
                                    Label("Copy IP address", systemImage: "doc.on.doc")
                                }
                            }
                        }
                    }
                }
                if !record.urls.isEmpty {
                    Section("URLs") {
                        ForEach(record.urls, id: \.self) { url in
                            HStack(spacing: 6) {
                                Text(url)
                                    .font(.caption)
                                    .lineLimit(2)
                                Spacer(minLength: 4)
                                CopyButton(text: url, confirmation: "Copied URL", label: "Copy URL")
                            }
                            .contextMenu {
                                Button {
                                    copyCenter.copy(url, confirmation: "Copied URL")
                                } label: {
                                    Label("Copy URL", systemImage: "doc.on.doc")
                                }
                            }
                        }
                    }
                }
                if let context = record.context, !context.isEmpty {
                    Section("Context") {
                        Text(context)
                            .font(.subheadline)
                    }
                }
            }
            .navigationTitle("Domain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .overlay(alignment: .bottom) { CopyToast() }
        }
    }
}

struct SiteLabel: View {
    let group: SiteGroup
    @EnvironmentObject var copyCenter: CopyCenter

    var body: some View {
        HStack(spacing: 6) {
            Text(group.site)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            if group.isIP { IPBadge() }
            if let category = DomainClassifier.dominantCategory(for: group.domains) {
                DomainCategoryBadge(category: category)
            }
            Spacer(minLength: 4)
            Text("\(group.domains.count) · \(group.hits.formatted())")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            CopyButton(text: group.site)
        }
        .contextMenu {
            Button {
                copyCenter.copy(group.site)
            } label: {
                Label("Copy domain", systemImage: "doc.on.doc")
            }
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
