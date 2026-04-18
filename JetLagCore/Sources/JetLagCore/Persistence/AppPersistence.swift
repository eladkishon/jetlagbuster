import Foundation
import SwiftData

public enum AppPersistence {

    public static let appGroupID = "group.com.eladkishon.jetlagbuster"

    public static let schema = Schema([
        UserProfileModel.self,
        TripModel.self,
        PlanActionModel.self
    ])

    public static func makeSharedContainer() -> ModelContainer {
        let config = storeConfig()
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Fallback: in-memory (useful for previews / corrupt store recovery)
            let memConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [memConfig])
        }
    }

    public static func makePreviewContainer() -> ModelContainer {
        let memConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try! ModelContainer(for: schema, configurations: [memConfig])
    }

    private static func storeConfig() -> ModelConfiguration {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let storeURL = groupURL.appending(path: "JetLagBuster.store")
            return ModelConfiguration(schema: schema, url: storeURL)
        }
        // Fallback: default local store (simulator without entitlement)
        return ModelConfiguration(schema: schema)
    }
}
