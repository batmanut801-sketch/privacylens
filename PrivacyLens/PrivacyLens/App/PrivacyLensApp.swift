import SwiftUI

@main
struct PrivacyLensApp: App {
    @StateObject private var store = ReportStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(.indigo)
        }
    }
}
