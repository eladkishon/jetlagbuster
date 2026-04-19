import Foundation

public enum CircadianMath {

    /// Signed time-zone delta in hours between origin at departure and destination at arrival.
    /// Positive = east (phase advance needed). Negative = west (phase delay needed).
    /// Collapses to the shorter direction (cap ±12h): e.g. NYC→Tokyo shows as -10 (westward), not +14.
    public static func signedDelta(
        originTZ: TimeZone,
        destinationTZ: TimeZone,
        departureDate: Date,
        arrivalDate: Date
    ) -> Double {
        let originOffset = Double(originTZ.secondsFromGMT(for: departureDate))
        let destOffset = Double(destinationTZ.secondsFromGMT(for: arrivalDate))
        var deltaSeconds = destOffset - originOffset
        let twelveHours: Double = 12 * 3600
        if deltaSeconds > twelveHours { deltaSeconds -= 24 * 3600 }
        if deltaSeconds < -twelveHours { deltaSeconds += 24 * 3600 }
        return deltaSeconds / 3600
    }

    /// Absolute Date at `minutesFromMidnight` in the given time zone for the calendar day containing `reference`.
    /// If the computed time is earlier than `reference` by more than 12h we add 24h (so "22:00 today" relative to a 23:30 reference becomes "22:00 tomorrow").
    public static func dateAtMinutes(
        _ minutesFromMidnight: Int,
        onDay reference: Date,
        timeZone: TimeZone
    ) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let startOfDay = cal.startOfDay(for: reference)
        let target = startOfDay.addingTimeInterval(TimeInterval(minutesFromMidnight * 60))
        return target
    }

    /// Round `date` to nearest `granularityMinutes` (default 15).
    public static func round(_ date: Date, toNearest granularityMinutes: Int = 15) -> Date {
        let granularity = TimeInterval(granularityMinutes * 60)
        let rounded = (date.timeIntervalSinceReferenceDate / granularity).rounded()
        return Date(timeIntervalSinceReferenceDate: rounded * granularity)
    }

    /// Normalize a minutes-from-midnight value to the range [0, 1440).
    public static func normalizeMinutes(_ m: Int) -> Int {
        ((m % 1440) + 1440) % 1440
    }

    /// Shift a time-of-day (in minutes from midnight) by `hours`. Returns a minutes-from-midnight value in [0, 1440).
    public static func shiftTimeOfDay(_ minutes: Int, byHours hours: Double) -> Int {
        let shifted = Double(minutes) + hours * 60
        let wrapped = shifted.truncatingRemainder(dividingBy: 1440)
        return normalizeMinutes(Int(wrapped.rounded()))
    }

    /// Clip a time window `[start, end]` to `[boundsStart, boundsEnd]`.
    /// Returns nil if the resulting intersection is empty.
    public static func clipWindow(
        start: Date, end: Date,
        toStart boundsStart: Date, toEnd boundsEnd: Date
    ) -> (start: Date, end: Date)? {
        let s = max(start, boundsStart)
        let e = min(end, boundsEnd)
        guard e > s else { return nil }
        return (s, e)
    }
}
