import Foundation
import SwiftData
import JetLagCore

enum DemoSeeder {
    static func seedIfRequested(container: ModelContainer) {
        guard ProcessInfo.processInfo.arguments.contains("--seed-demo") else { return }
        let ctx = ModelContext(container)

        // Wipe
        try? ctx.delete(model: UserProfileModel.self)
        try? ctx.delete(model: TripModel.self)
        try? ctx.delete(model: PlanActionModel.self)

        // Profile
        let profile = UserProfileModel(
            habitualBedtimeMinutes: 23 * 60,
            habitualWaketimeMinutes: 7 * 60,
            age: 34, sex: .unspecified,
            useCaffeine: true, useMelatonin: true
        )
        ctx.insert(profile)

        // Trip — NYC → LON departing in 4 days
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
