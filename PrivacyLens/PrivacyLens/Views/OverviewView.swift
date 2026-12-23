import SwiftUI

struct OverviewView: View {
    @EnvironmentObject var store: ReportStore
    @EnvironmentObject var copyCenter: CopyCenter

    var body: some View {
        let totals = OverviewTotals.make(reports: store.scopedReports)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if store.reports.isEmpty {
                    EmptyStateView(
                        title: "Nothing to show yet",
                        message: "Import your App Privacy Report file on the Reports tab.",
                        systemImage: "chart.bar"
                    )
                } else {
                    HStack {
                        Text("Scope")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        ReportScopePicker()
                    }
                    .padding(.horizontal, 4)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        StatCard(title: "Apps seen", value: totals.apps.formatted(), systemImage: "square.grid.2x2", tint: .blue)
                        StatCard(title: "Sensors & permissions used", value: totals.accessTypes.formatted(), systemImage: "hand.raised", tint: .purple)
                        StatCard(title: "Unique domains contacted", value: totals.domains.formatted(), systemImage: "globe", tint: .teal)
                        StatCard(title: "Tracking domains seen", value: totals.trackingDomains.formatted(), systemImage: "exclamationmark.shield", tint: .orange)
                    }

                    if !totals.topTrackingDomains.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Top tracking domains")
                                .font(.headline)
                            ForEach(totals.topTrackingDomains.indices, id: \.self) { index in
                                let item = totals.topTrackingDomains[index]
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.domain)
                                            .font(.subheadline)
                                            .lineLimit(1)
                                        HStack(spacing: 6) {
                                            DomainCategoryBadge(category: DomainClassifier.category(forDomain: item.domain, appleTracker: true))
                                            Text("\(item.apps) app\(item.apps == 1 ? "" : "s")")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer(minLength: 6)
                                    Text("\(item.hits.formatted()) hits")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    CopyButton(text: item.domain)
                                }
                                .padding(.vertical, 3)
                                .contextMenu {
                                    Button {
                                        copyCenter.copy(item.domain)
                                    } label: {
                                        Label("Copy domain", systemImage: "doc.on.doc")
                                    }
                                }
                                if index != totals.topTrackingDomains.count - 1 { Divider() }
                            }
                        }
                        .padding(14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if !totals.topApps.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Most active apps")
                                .font(.headline)
                            ForEach(totals.topApps.prefix(5).map { $0.bundleId }, id: \.self) { bundleId in
                                if let item = totals.topApps.first(where: { $0.bundleId == bundleId }) {
                                    HStack(spacing: 8) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(BundleNames.name(for: bundleId))
                                                .font(.subheadline)
                                                .lineLimit(1)
                                            Text("\(item.accesses) sensor or permission accesses")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 6)
                                        Text("\(item.hits.formatted()) hits")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    .padding(.vertical, 3)
                                }
                            }
                        }
                        .padding(14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Overview")
    }
}
