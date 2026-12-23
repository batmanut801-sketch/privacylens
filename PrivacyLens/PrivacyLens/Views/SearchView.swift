import SwiftUI

struct SearchView: View {
    @EnvironmentObject var store: ReportStore
    @EnvironmentObject var copyCenter: CopyCenter
    @State private var query = ""

    private func groups(from hits: [SearchHit]) -> [(bundleId: String, hits: [SearchHit])] {
        Dictionary(grouping: hits, by: { $0.bundleId })
            .map { key, value in
                (bundleId: key, hits: value.sorted { a, b in
                    (a.domain?.hits ?? Int.max) > (b.domain?.hits ?? Int.max)
                })
            }
            .sorted { a, b in
                BundleNames.name(for: a.bundleId).localizedCaseInsensitiveCompare(BundleNames.name(for: b.bundleId)) == .orderedAscending
            }
    }

    var body: some View {
        let hits = Analysis.search(query: query, in: store.scopedReports)
        let sections = groups(from: hits)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        List {
            if !store.reports.isEmpty {
                Section {
                    HStack {
                        Text("Scope")
                            .foregroundStyle(.secondary)
                        Spacer()
                        ReportScopePicker()
                    }
                }
            }
            if store.reports.isEmpty {
                Section {
                    EmptyStateView(
                        title: "No reports yet",
                        message: "Import a report on the Reports tab first.",
                        systemImage: "magnifyingglass"
                    )
                }
            } else if trimmed.isEmpty {
                Section {
                    EmptyStateView(
                        title: "Search your report",
                        message: "Type a domain, subdomain, IP address, URL or app name to see which apps contacted it.",
                        systemImage: "magnifyingglass"
                    )
                }
            } else if hits.isEmpty {
                Section {
                    EmptyStateView(
                        title: "No matches",
                        message: "Nothing in the selected reports matches “\(trimmed)”.",
                        systemImage: "magnifyingglass"
                    )
                }
            } else {
                ForEach(sections, id: \.bundleId) { section in
                    Section {
                        ForEach(section.hits) { hit in
                            if let record = hit.domain {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(record.domain)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                        DomainCategoryBadge(category: DomainClassifier.category(for: record))
                                        if record.isIPAddress { IPBadge() }
                                        Spacer(minLength: 4)
                                        Text("\(record.hits.formatted()) hits")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                        CopyButton(text: record.domain)
                                    }
                                    ForEach(hit.matches.filter { $0 != record.domain }.prefix(4), id: \.self) { match in
                                        Text(match)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .contextMenu {
                                                Button {
                                                    copyCenter.copy(match)
                                                } label: {
                                                    Label("Copy domain", systemImage: "doc.on.doc")
                                                }
                                            }
                                    }
                                }
                                .padding(.vertical, 2)
                                .contextMenu {
                                    Button {
                                        copyCenter.copy(record.domain)
                                    } label: {
                                        Label("Copy domain", systemImage: "doc.on.doc")
                                    }
                                }
                            } else {
                                Text("Matched app name")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text(BundleNames.name(for: section.bundleId))
                    }
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Domain, IP, URL or app")
        .navigationTitle("Search")
    }
}
