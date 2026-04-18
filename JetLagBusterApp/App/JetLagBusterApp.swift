import SwiftUI
import SwiftData
import JetLagCore

@main
struct JetLagBusterApp: App {
    let container: ModelContainer

    init() {
        container = AppPersistence.makeSharedContainer()
        DemoSeeder.seedIfRequested(container: container)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
        }
    }
}
