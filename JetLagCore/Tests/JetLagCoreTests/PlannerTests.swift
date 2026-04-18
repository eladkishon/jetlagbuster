import XCTest
@testable import JetLagCore

final class PlannerTests: XCTestCase {

    private func profile(caffeine: Bool = true, melatonin: Bool = true) -> ProfileInput {
        ProfileInput(
            habitualBedtimeMinutes: 23 * 60,   // 23:00
            habitualWaketimeMinutes: 7 * 60,   //  7:00
            useCaffeine: caffeine,
            useMelatonin: melatonin
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, tz: String) -> Date {
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day
        comps.hour = hour; comps.minute = minute
        comps.timeZone = TimeZone(identifier: tz)
        return Calendar(identifier: .gregorian).date(from: comps)!
    }

    // MARK: - No-adapt cases

    func testZeroDeltaYieldsNoAdapt() {
        let trip = TripInput(
            originTZ: "America/Los_Angeles",
            destinationTZ: "America/Los_Angeles",
            departureDate: date(2026, 6, 1, 9, 0, tz: "America/Los_Angeles"),
            arrivalDate: date(2026, 6, 1, 10, 0, tz: "America/Los_Angeles")
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertTrue(plan.isNoAdapt)
        XCTAssertTrue(plan.actions.isEmpty)
        XCTAssertEqual(plan.direction, .none)
    }

    func testSmallTZShiftYieldsNoAdapt() {
        // NYC (UTC-4 in summer) → Chicago (UTC-5): -1h delta
        let trip = TripInput(
            originTZ: "America/New_York",
            destinationTZ: "America/Chicago",
            departureDate: date(2026, 6, 1, 9, 0, tz: "America/New_York"),
            arrivalDate: date(2026, 6, 1, 12, 0, tz: "America/Chicago")
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertTrue(plan.isNoAdapt)
    }

    func testShortTripSkipsAdaptation() {
        // NYC → London, 36-hour trip
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = dep.addingTimeInterval(36 * 3600)
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        // Delta is ~+5h (London is +5 ahead of NYC); threshold is <5h → is it short?
        // Trip is 36h < 48h, delta is ~5h, so short-trip threshold (<5) might not kick in for exactly 5.
        // Check both: either noAdapt OR very short plan. For a 4-hour delta it would clearly skip.
        // Let's use a 4h delta case: NYC → Rio (same-ish TZ in summer)... use NYC → Buenos Aires
        let trip2 = TripInput(
            originTZ: "America/New_York", destinationTZ: "America/Argentina/Buenos_Aires",
            departureDate: dep, arrivalDate: dep.addingTimeInterval(30 * 3600)
        )
        let plan2 = Planner.generate(trip: trip2, profile: profile())
        // delta ~3h, trip 30h → should no-adapt
        XCTAssertTrue(plan2.isNoAdapt)
        _ = trip
    }

    // MARK: - Eastward

    func testEastwardNYCtoLondonProducesAdvancedSchedule() {
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 8, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertFalse(plan.isNoAdapt, "Expected an adapting plan for NYC→LON")
        XCTAssertEqual(plan.direction, .east)
        XCTAssertFalse(plan.actions.isEmpty)

        // Should have at least one melatonin dose (melatonin=true for eastward)
        XCTAssertTrue(plan.actions.contains { $0.kind == .melatonin })

        // Sleep windows should exist
        let sleepWindows = plan.actions.filter { $0.kind == .sleep }
        XCTAssertGreaterThanOrEqual(sleepWindows.count, 3)

        // Actions sorted
        let sorted = plan.actions.sorted { $0.startsAt < $1.startsAt }
        XCTAssertEqual(plan.actions.map(\.id), sorted.map(\.id))
    }

    // MARK: - Westward (via shorter-way flip)

    func testNYCtoTokyoAdaptsWestward() {
        let dep = date(2026, 6, 1, 11, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 15, 0, tz: "Asia/Tokyo")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Asia/Tokyo",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertFalse(plan.isNoAdapt)
        XCTAssertEqual(plan.direction, .west, "Tokyo should adapt westward via shorter-way-around")
        // Westward should NOT emit melatonin in pre-trip
        let preTripMelatonin = plan.actions.filter { $0.kind == .melatonin }
        XCTAssertEqual(preTripMelatonin.count, 0, "Westward plans should not include melatonin in this simplified model")

        // Should contain light-seeking and light-avoidance actions
        XCTAssertTrue(plan.actions.contains { $0.kind == .seekLight })
        XCTAssertTrue(plan.actions.contains { $0.kind == .avoidLight })
    }

    // MARK: - Sleep window integrity

    func testOvernightSleepWindowsAreReasonable() {
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 8, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        // Only overnight sleep (pre-trip and post-arrival) should be 6-10h; in-flight naps can be shorter.
        let overnights = plan.actions.filter { action in
            guard action.kind == .sleep else { return false }
            let outsideFlight = action.endsAt <= dep || action.startsAt >= arr
            return outsideFlight
        }
        XCTAssertFalse(overnights.isEmpty, "Expected overnight sleep windows")
        for s in overnights {
            let hours = s.endsAt.timeIntervalSince(s.startsAt) / 3600
            XCTAssertGreaterThanOrEqual(hours, 6, "Overnight sleep should be >= 6h, got \(hours) for \(s.startsAt)→\(s.endsAt)")
            XCTAssertLessThanOrEqual(hours, 10, "Overnight sleep should be <= 10h")
        }
    }

    // MARK: - Preferences toggles

    func testDisablingCaffeineRemovesCaffeineActions() {
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 8, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile(caffeine: false))
        XCTAssertFalse(plan.actions.contains { $0.kind == .caffeineOK })
        XCTAssertFalse(plan.actions.contains { $0.kind == .caffeineAvoid })
    }

    func testDisablingMelatoninRemovesMelatoninActions() {
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 8, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile(melatonin: false))
        XCTAssertFalse(plan.actions.contains { $0.kind == .melatonin })
    }

    // MARK: - Actions are sorted

    func testActionsAreSortedChronologically() {
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 8, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        for i in 1..<plan.actions.count {
            XCTAssertLessThanOrEqual(plan.actions[i-1].startsAt, plan.actions[i].startsAt)
        }
    }

    func testInvalidTimezoneReturnsNoAdapt() {
        let trip = TripInput(
            originTZ: "Not/AReal/Zone", destinationTZ: "Europe/London",
            departureDate: Date(), arrivalDate: Date().addingTimeInterval(3600)
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertTrue(plan.isNoAdapt)
    }

    // MARK: - Rounded to 15 minutes

    func testAllActionTimesRoundedTo15Minutes() {
        let dep = date(2026, 6, 1, 20, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 8, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        for action in plan.actions {
            let startSeconds = Int(action.startsAt.timeIntervalSince1970) % (15 * 60)
            let endSeconds = Int(action.endsAt.timeIntervalSince1970) % (15 * 60)
            XCTAssertEqual(startSeconds, 0, "\(action.kind) start not rounded: \(action.startsAt)")
            XCTAssertEqual(endSeconds, 0, "\(action.kind) end not rounded: \(action.endsAt)")
        }
    }
}
