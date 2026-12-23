import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: ReportStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { ReportsView() }
                .tabItem { Label("Reports", systemImage: "doc.text") }
                .tag(0)
            NavigationStack { OverviewView() }
                .tabItem { Label("Overview", systemImage: "chart.bar.fill") }
                .tag(1)
            NavigationStack { AppsView() }
                .tabItem { Label("Apps", systemImage: "square.grid.2x2.fill") }
                .tag(2)
            NavigationStack { SearchView() }
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(3)
            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis.circle") }
                .tag(4)
        }
        .onAppear {
            LaunchLog.write("Main screen shown")
            store.importPendingSharedFiles()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.importPendingSharedFiles() }
        }
        .onChange(of: selection) { _, tab in
            LaunchLog.write("Tab \(tab) shown")
        }
        .overlay(alignment: .bottom) { CopyToast() }
    }
}

struct MoreView: View {
    @EnvironmentObject var store: ReportStore

    private var openReviewCount: Int {
        guard let report = store.reviewReport() else { return 0 }
        return store.reviewDiffs(for: report).filter { store.status(for: $0.bundleId, reportId: report.id) == nil }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Explore") {
                    NavigationLink {
                        TimeView()
                    } label: {
                        Label("Time", systemImage: "clock")
                    }
                    NavigationLink {
                        CompareView()
                    } label: {
                        Label("Compare", systemImage: "arrow.left.arrow.right")
                    }
                }
                Section("Review") {
                    NavigationLink {
                        ReviewView()
                    } label: {
                        HStack {
                            Label("Apps to review", systemImage: "checklist")
                            Spacer()
                            if openReviewCount > 0 {
                                Text("\(openReviewCount)")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.2), in: Capsule())
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }
                Section("App") {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Settings & About", systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle("More")
        }
    }
}
