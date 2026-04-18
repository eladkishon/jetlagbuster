import XCTest
@testable import JetLagCore

final class CircadianMathTests: XCTestCase {

    func testSignedDeltaEastward() {
        let nyc = TimeZone(identifier: "America/New_York")!
        let london = TimeZone(identifier: "Europe/London")!
        let departure = Date(timeIntervalSince1970: 1_800_000_000)
        let arrival = departure.addingTimeInterval(7 * 3600)
        let delta = CircadianMath.signedDelta(
            originTZ: nyc, destinationTZ: london,
            departureDate: departure, arrivalDate: arrival
        )
        // NYC is UTC-5/-4 (DST), London is UTC+0/+1. Difference is +4 or +5 depending on DST alignment.
        XCTAssertGreaterThan(delta, 3)
        XCTAssertLessThan(delta, 6)
    }

    func testSignedDeltaShorterWayAround() {
        let nyc = TimeZone(identifier: "America/New_York")!
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        let departure = Date(timeIntervalSince1970: 1_800_000_000)
        let arrival = departure.addingTimeInterval(14 * 3600)
        let delta = CircadianMath.signedDelta(
            originTZ: nyc, destinationTZ: tokyo,
            departureDate: departure, arrivalDate: arrival
        )
        // Raw delta is +13 or +14; shorter way around flips to negative (westward)
        XCTAssertLessThan(delta, 0)
        XCTAssertGreaterThan(delta, -12)
    }

    func testSameTimezoneHasZeroDelta() {
        let sfo = TimeZone(identifier: "America/Los_Angeles")!
        let lax = TimeZone(identifier: "America/Los_Angeles")!
        let departure = Date(timeIntervalSince1970: 1_800_000_000)
        let arrival = departure.addingTimeInterval(1 * 3600)
        let delta = CircadianMath.signedDelta(
            originTZ: sfo, destinationTZ: lax,
            departureDate: departure, arrivalDate: arrival
        )
        XCTAssertEqual(delta, 0, accuracy: 0.01)
    }

    func testShiftTimeOfDayWrapsAroundMidnight() {
        // 22:00 shifted 4h later = 02:00 (next day, but as time-of-day that's 120 min from midnight)
        let result = CircadianMath.shiftTimeOfDay(22 * 60, byHours: 4)
        XCTAssertEqual(result, 2 * 60)
    }

    func testShiftTimeOfDayNegativeShift() {
        // 02:00 shifted -4h = 22:00 previous day (time-of-day: 22*60 = 1320)
        let result = CircadianMath.shiftTimeOfDay(2 * 60, byHours: -4)
        XCTAssertEqual(result, 22 * 60)
    }

    func testRoundToNearest15() {
        let d = Date(timeIntervalSince1970: 1_800_000_007) // arbitrary
        let r = CircadianMath.round(d, toNearest: 15)
        let seconds = Int(r.timeIntervalSince1970) % (15 * 60)
        XCTAssertEqual(seconds, 0)
    }

    func testDateAtMinutesRespectsTimeZone() {
        let nyc = TimeZone(identifier: "America/New_York")!
        // Pick a known moment in DST: 2024-06-15 12:00 UTC = 08:00 NYC
        var comps = DateComponents()
        comps.year = 2024; comps.month = 6; comps.day = 15; comps.hour = 12
        comps.timeZone = TimeZone(identifier: "UTC")
        let ref = Calendar(identifier: .gregorian).date(from: comps)!

        let nine_am_nyc = CircadianMath.dateAtMinutes(9 * 60, onDay: ref, timeZone: nyc)
        // Should be 2024-06-15 09:00 NYC = 13:00 UTC
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = nyc
        let hourNYC = cal.component(.hour, from: nine_am_nyc)
        let minNYC = cal.component(.minute, from: nine_am_nyc)
        XCTAssertEqual(hourNYC, 9)
        XCTAssertEqual(minNYC, 0)
    }
}
