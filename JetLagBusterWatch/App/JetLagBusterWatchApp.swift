import SwiftUI
import SwiftData
import JetLagCore

@main
struct JetLagBusterWatchApp: App {
    let container: ModelContainer

    init() {
        container = AppPersistence.makeSharedContainer()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .modelContainer(container)
        }
    }
}
