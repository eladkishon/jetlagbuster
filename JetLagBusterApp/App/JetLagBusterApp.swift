import SwiftUI
import SwiftData
import UserNotifications
import JetLagCore

@main
struct JetLagBusterApp: App {
    let container: ModelContainer

    init() {
        container = AppPersistence.makeSharedContainer()
        DemoSeeder.seedIfRequested(container: container)
        // Install notification delegate so banners show in foreground and taps are handled.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
        }
    }
}
