import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject var store: ReportStore
    @State private var confirmDelete = false

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        List {
            Section("About") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("PrivacyLens")
                        .font(.title3.bold())
                    Text("Version \(appVersion)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("A free, on-device viewer for Apple's App Privacy Report. No accounts. No cloud. No analytics. No ads. No paywall. No in-app purchases.")
                        .font(.subheadline)
                }
                .padding(.vertical, 2)
            }

            Section("Where the data comes from") {
                Text("1. Open Settings > Privacy & Security > App Privacy Report.")
                Text("2. Turn on App Privacy Report if it is off. iPhone records app activity, sensor access and network activity for the report.")
                Text("3. Export the report: tap “Export App Privacy Report”, then choose PrivacyLens in the share sheet. Or save the .ndjson file to Files and import it on the Reports tab.")
                Text("4. You can also drop .ndjson files into On My iPhone > PrivacyLens in the Files app.")
            }
            .font(.subheadline)

            Section("Your privacy") {
                Text("All analysis happens on this iPhone. Imported reports are stored only in this app's own Application Support folder. Nothing is uploaded. The app has no network code.")
                Text("A domain is marked as a tracker when Apple's export flags it (domainType 1). Apple describes these as domains that may collect information across apps and websites.")
                Text("Domain categories (Ads, Attribution, Affiliate, Analytics, Crash, Social, Content/CDN, Other) come from a local built-in list and name rules in the app. The app makes no network calls to classify a domain.")
                Text("Categories are inferred from domain names only. The report does not show cookies, tracking pixels, UTM tags, server-side postbacks, conversion APIs or device fingerprints.")
            }
            .font(.subheadline)

            Section("Storage") {
                LabeledContent("Reports stored", value: "\(store.reports.count)")
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Open iOS Settings", systemImage: "gearshape")
                }
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete all reports", systemImage: "trash")
                }
            }

            Section("Diagnostics") {
                Text("The app writes its last start steps to \(LaunchLog.fileName) in On My iPhone > PrivacyLens. Send this file if the app closes on its own.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                let recent = LaunchLog.lastLines(LaunchLog.readText(), count: 8)
                Text(recent.isEmpty ? "No log lines yet." : recent)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Section("Support") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("I'm here helping the community and would appreciate your help. Venmo me at")
                        .font(.subheadline)
                    if let url = URL(string: "https://venmo.com/u/Frank-Contreras-80") {
                        Link("https://venmo.com/u/Frank-Contreras-80", destination: url)
                            .font(.subheadline)
                    }
                }
                .padding(.vertical, 2)
            }

            Section {
                Text("MIT License. Made for Frank.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Delete all reports and review marks?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete all reports", role: .destructive) {
                store.deleteAllReportsAndMarks()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every imported report summary from this iPhone.")
        }
    }
}
