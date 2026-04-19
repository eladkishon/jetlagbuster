import SwiftUI
import SwiftData
import JetLagCore

@main
struct JetLagBusterWatchApp: App {
    let container: ModelContainer

    init() {
        container = AppPersistence.makeSharedContainer()
        WatchDemoSeeder.seedIfRequested(container: container)
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .modelContainer(container)
        }
    }
}

/// Watch-side demo seed — used when capturing screenshots with `--seed-demo`.
/// Mirrors JetLagBusterApp/App/DemoSeeder so both sims can be screenshotted independently.
enum WatchDemoSeeder {
    static func seedIfRequested(container: ModelContainer) {
        guard ProcessInfo.processInfo.arguments.contains("--seed-demo") else { return }
        let ctx = ModelContext(container)

        try? ctx.delete(model: UserProfileModel.self)
        try? ctx.delete(model: TripModel.self)
        try? ctx.delete(model: PlanActionModel.self)

        let profile = UserProfileModel(
            habitualBedtimeMinutes: 23 * 60,
            habitualWaketimeMinutes: 7 * 60,
            age: 34, sex: .unspecified,
            useCaffeine: true, useMelatonin: true
        )
        ctx.insert(profile)

        let dep = Calendar.current.date(byAdding: .day, value: 4, to: Date())!
        var depComps = Calendar.current.dateComponents([.year, .month, .day], from: dep)
        depComps.hour = 20; depComps.minute = 30
        depComps.timeZone = TimeZone(identifier: "America/New_York")
        let departure = Calendar.current.date(from: depComps)!
        let arrival = departure.addingTimeInterval(7 * 3600 + 15 * 60)

        let trip = TripModel(
            originIATA: "JFK", originCity: "New York",
            originTZ: "America/New_York",
            destinationIATA: "LHR", destinationCity: "London",
            destinationTZ: "Europe/London",
            departureDate: departure, arrivalDate: arrival,
            flightCode: "BA112", airlineName: "British Airways",
            isActive: true
        )
        ctx.insert(trip)

        let plan = Planner.generate(trip: trip.toInput(), profile: profile.toInput())
        for action in plan.actions {
            let model = PlanActionModel(from: action)
            model.trip = trip
            ctx.insert(model)
        }

        try? ctx.save()
    }
}
