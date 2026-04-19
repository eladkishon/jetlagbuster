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

    func testModerateShiftAlwaysAdaptsRegardlessOfFlightDuration() {
        // Flight duration (arrival - departure) should NOT trigger no-adapt — we don't know
        // how long the user stays at destination. A 4h shift with an 8h flight should plan.
        let dep = date(2026, 6, 1, 22, 0, tz: "Asia/Bangkok")
        let arr = dep.addingTimeInterval(8 * 3600 + 30 * 60)  // 8.5h flight
        let trip = TripInput(
            originTZ: "Asia/Bangkok", destinationTZ: "Asia/Jerusalem",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertFalse(plan.isNoAdapt, "BKK→TLV with ~4-5h shift should always produce a plan, regardless of flight length")
        XCTAssertFalse(plan.actions.isEmpty)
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
        // Westward MAY emit melatonin (opt-in for shifts >= 4h, with uncertainty disclaimer per Burgess 2011).
        // The presence is allowed; the rationale text must flag it as optional/uncertain.
        let westMelatonin = plan.actions.filter { $0.kind == .melatonin }
        for m in westMelatonin {
            XCTAssertTrue(m.rationale.lowercased().contains("optional") || m.rationale.lowercased().contains("uncertain"),
                          "Westward melatonin must be flagged as optional/uncertain (Burgess 2011)")
        }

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

    // MARK: - Burgess in-flight protocol (CBTmin-anchored 4h windows)

    /// Westward red-eye: BKK→TLV. Departure 21:00 BKK (= 17:00 TLV);
    /// arrival 06:00 BKK next day (= 02:00 TLV). User habit 23:00–07:00 BKK
    /// → BKK CBTmin = 04:00 BKK. Per Burgess, 04:00–08:00 BKK should be SLEEP
    /// (4h post-CBTmin = avoid-light = sleep).
    func testWestwardRedEyeEmitsInFlightSleep() {
        let dep = date(2026, 6, 1, 21, 0, tz: "Asia/Bangkok")
        let arr = date(2026, 6, 2, 6, 0, tz: "Asia/Bangkok")  // 9h flight in BKK time
        let trip = TripInput(
            originTZ: "Asia/Bangkok", destinationTZ: "Asia/Jerusalem",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertEqual(plan.direction, .west)

        // Expected nap window: 04:00–06:00 BKK (clipped from 04:00–08:00 by flight end)
        let bkkCbtMin = date(2026, 6, 2, 4, 0, tz: "Asia/Bangkok")
        let inFlightNaps = plan.actions.filter { action in
            action.kind == .nap && action.startsAt >= dep && action.endsAt <= arr
        }
        XCTAssertFalse(inFlightNaps.isEmpty, "Westward red-eye must emit an in-flight .nap (Burgess 2011)")
        let napStart = inFlightNaps.first!.startsAt
        XCTAssertEqual(napStart.timeIntervalSince(bkkCbtMin), 0, accuracy: 30 * 60,
                       "Westward in-flight nap should start at BKK CBTmin (~04:00 BKK)")

        // No .seekLight should span the whole flight — it must be the pre-CBTmin chunk only
        let inFlightSeekLights = plan.actions.filter { action in
            action.kind == .seekLight && action.startsAt < arr && action.endsAt > dep
        }
        for sl in inFlightSeekLights {
            XCTAssertLessThanOrEqual(sl.endsAt, bkkCbtMin.addingTimeInterval(15 * 60),
                                     "Westward in-flight seek-light must end at/before CBTmin")
        }
    }

    /// Eastward overnight long-haul: JFK→LHR with arrival 11:00 LON (= 06:00 NYC),
    /// giving a 9h flight that crosses NYC CBTmin (04:00) AND extends 2h past.
    /// User habit 23:00–07:00 NYC → NYC CBTmin = 04:00 NYC.
    /// Per Burgess: 00:00–04:00 NYC (pre-CBTmin) → SLEEP. 04:00–06:00 NYC (post-CBTmin clipped by arrival) → SEEK LIGHT.
    func testEastwardOvernightEmitsSleepThenSeekLight() {
        let dep = date(2026, 6, 1, 21, 0, tz: "America/New_York")
        let arr = date(2026, 6, 2, 11, 0, tz: "Europe/London")
        let trip = TripInput(
            originTZ: "America/New_York", destinationTZ: "Europe/London",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        XCTAssertEqual(plan.direction, .east)

        let inFlight = plan.actions.filter { $0.startsAt >= dep && $0.endsAt <= arr }
        let naps = inFlight.filter { $0.kind == .nap }
        let seekLights = inFlight.filter { $0.kind == .seekLight }
        XCTAssertFalse(naps.isEmpty, "Eastward overnight must emit in-flight .nap before CBTmin")
        XCTAssertFalse(seekLights.isEmpty, "Eastward overnight must emit in-flight .seekLight after CBTmin")

        // Sanity: nap must come before seekLight (pre-CBTmin then post-CBTmin)
        if let nap = naps.first, let sl = seekLights.first {
            XCTAssertLessThanOrEqual(nap.startsAt, sl.startsAt,
                                     "Pre-CBTmin nap should precede post-CBTmin seek-light (eastward)")
        }
    }

    /// In-flight `.nap` and `.seekLight` must never overlap on the same minute.
    func testInFlightNapAndSeekLightDoNotOverlap() {
        let dep = date(2026, 6, 1, 21, 0, tz: "Asia/Bangkok")
        let arr = date(2026, 6, 2, 6, 0, tz: "Asia/Bangkok")
        let trip = TripInput(
            originTZ: "Asia/Bangkok", destinationTZ: "Asia/Jerusalem",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile())
        let naps = plan.actions.filter { $0.kind == .nap }
        let seekLights = plan.actions.filter { $0.kind == .seekLight }
        for n in naps {
            for s in seekLights {
                let overlap = !(n.endsAt <= s.startsAt || s.endsAt <= n.startsAt)
                XCTAssertFalse(overlap, ".nap [\(n.startsAt)–\(n.endsAt)] overlaps .seekLight [\(s.startsAt)–\(s.endsAt)]")
            }
        }
    }

    /// `.caffeineAvoid` must precede every in-flight `.nap` window when caffeine is enabled.
    func testCaffeineAvoidPrecedesInFlightNap() {
        let dep = date(2026, 6, 1, 21, 0, tz: "Asia/Bangkok")
        let arr = date(2026, 6, 2, 6, 0, tz: "Asia/Bangkok")
        let trip = TripInput(
            originTZ: "Asia/Bangkok", destinationTZ: "Asia/Jerusalem",
            departureDate: dep, arrivalDate: arr
        )
        let plan = Planner.generate(trip: trip, profile: profile(caffeine: true))
        let inFlightNaps = plan.actions.filter { $0.kind == .nap && $0.startsAt >= dep && $0.endsAt <= arr }
        for nap in inFlightNaps {
            let avoidsCovering = plan.actions.contains { a in
                a.kind == .caffeineAvoid &&
                a.startsAt <= nap.startsAt &&
                a.endsAt >= nap.startsAt
            }
            XCTAssertTrue(avoidsCovering,
                          ".nap at \(nap.startsAt) lacks a preceding .caffeineAvoid window")
        }
    }
}
