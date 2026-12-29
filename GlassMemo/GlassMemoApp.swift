import SwiftUI

@main
struct GlassMemoApp: App {
    @StateObject private var store = MemoStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(GlassPalette.azure)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active, store.config.isConfigured, store.config.autoSync {
                        Task { await store.sync() }
                    }
                }
        }
    }
}
