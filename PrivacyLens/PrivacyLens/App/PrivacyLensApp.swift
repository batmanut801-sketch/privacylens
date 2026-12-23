import SwiftUI

@main
struct PrivacyLensApp: App {
    @StateObject private var store = ReportStore()
    @StateObject private var copyCenter = CopyCenter()

    init() {
        LaunchLog.installCrashHandlers()
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        LaunchLog.write("App launch, build \(build)")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(copyCenter)
                .tint(.indigo)
        }
    }
}
