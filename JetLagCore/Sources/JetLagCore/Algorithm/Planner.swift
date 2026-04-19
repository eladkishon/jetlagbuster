import Foundation

public enum Planner {

    // Asymmetric shift rates based on published circadian research.
    // East (phase advance) is biologically harder because the intrinsic period is ~24.2h.
    // Refs: Eastman & Burgess 2009; Czeisler 1999.
    public static let shiftPerDayEastHours: Double = 1.0
    public static let shiftPerDayWestHours: Double = 1.75
    public static let maxPreTripDays = 3
    public static let noAdaptThresholdHours: Double = 3

    public static func generate(trip: TripInput, profile: ProfileInput) -> GeneratedPlan {
        guard let originTZ = TimeZone(identifier: trip.originTZ),
              let destTZ = TimeZone(identifier: trip.destinationTZ)
        else {
            return GeneratedPlan(signedDeltaHours: 0, direction: .none,
                                 noAdaptReason: "Invalid time zone identifiers.", actions: [])
        }

        let delta = CircadianMath.signedDelta(
            originTZ: originTZ, destinationTZ: destTZ,
            departureDate: trip.departureDate, arrivalDate: trip.arrivalDate
        )

        let direction: GeneratedPlan.Direction = {
            if abs(delta) < 0.5 { return .none }
            return delta > 0 ? .east : .west
        }()

        if abs(delta) < noAdaptThresholdHours {
            return GeneratedPlan(
                signedDeltaHours: delta, direction: direction,
                noAdaptReason: "Your destination is within \(noAdaptThresholdHours.formattedInt()) hours of home — no jet lag plan needed.",
                actions: []
            )
        }
        // Note: we deliberately don't apply a "short-trip skip" rule here. We only have the
        // flight duration (departure→arrival), not how long the user stays at the destination.
        // Any flight under 48h would otherwise trigger the skip for moderate shifts, which is wrong.

        let shiftSign: Double = (direction == .east) ? -1 : 1
        let baseShift = (direction == .east) ? shiftPerDayEastHours : shiftPerDayWestHours
        let effectiveShiftPerDay = baseShift * profile.chronotype.shiftMultiplier(eastward: direction == .east)
        let preTripDays = min(Int(ceil(abs(delta) / effectiveShiftPerDay)), maxPreTripDays)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = originTZ
        let departureDay = cal.startOfDay(for: trip.departureDate)

        var actions: [PlannedAction] = []

        // Pre-trip days (in origin TZ)
        if preTripDays > 0 {
            for i in 1...preTripDays {
                let daysBeforeDeparture = preTripDays - i + 1
                let shiftHours = Double(i) * effectiveShiftPerDay * shiftSign
                guard let refDay = cal.date(byAdding: .day, value: -daysBeforeDeparture, to: departureDay) else { continue }
                actions.append(contentsOf: emitDayActions(
                    refDay: refDay, timeZone: originTZ,
                    profile: profile, direction: direction,
                    shiftHours: shiftHours, phase: .preTrip(day: i, total: preTripDays)
                ))
            }
        }

        // In-flight guidance (for flights >= 4h)
        let flightDuration = trip.arrivalDate.timeIntervalSince(trip.departureDate)
        if flightDuration >= 4 * 3600 {
            let midFlight = trip.departureDate.addingTimeInterval(flightDuration / 2)
            let windowStart = midFlight.addingTimeInterval(-1.5 * 3600)
            let windowEnd = midFlight.addingTimeInterval(1.5 * 3600)
            if direction == .east {
                actions.append(PlannedAction(
                    kind: .nap, startsAt: windowStart, endsAt: windowEnd,
                    rationale: "In-flight nap — eyemask on, cabin dark — to help your body clock shift earlier."
                ))
                if profile.useCaffeine {
                    actions.append(PlannedAction(
                        kind: .caffeineAvoid,
                        startsAt: windowStart.addingTimeInterval(-4 * 3600),
                        endsAt: windowEnd,
                        rationale: "Skip caffeine before and during the in-flight sleep window."
                    ))
                }
            } else {
                actions.append(PlannedAction(
                    kind: .seekLight, startsAt: windowStart, endsAt: windowEnd,
                    rationale: "Stay awake — open the window shade or use cabin light — to delay your body clock."
                ))
                if profile.useCaffeine {
                    actions.append(PlannedAction(
                        kind: .caffeineOK, startsAt: windowStart, endsAt: windowEnd,
                        rationale: "Caffeine helps keep you awake during this westward-delay window."
                    ))
                }
                // Also offer a flexible "sleep if possible" window late in the flight (after the stay-awake period)
                let sleepPossibleStart = windowEnd
                let sleepPossibleEnd = min(trip.arrivalDate.addingTimeInterval(-30 * 60), windowEnd.addingTimeInterval(2 * 3600))
                if sleepPossibleEnd > sleepPossibleStart.addingTimeInterval(45 * 60) {
                    actions.append(PlannedAction(
                        kind: .sleepIfPossible,
                        startsAt: sleepPossibleStart, endsAt: sleepPossibleEnd,
                        rationale: "If you get tired, a short rest here is fine — but don't force it."
                    ))
                }
            }
        }

        // Post-arrival days (in destination TZ)
        let shiftAtDeparture = Double(preTripDays) * effectiveShiftPerDay
        let remainingShift = max(0, abs(delta) - shiftAtDeparture)
        let postArrivalShiftDays = Int(ceil(remainingShift / effectiveShiftPerDay))
        let totalPostDays = max(postArrivalShiftDays + 1, 2)  // at least one settle day

        var destCal = Calendar(identifier: .gregorian)
        destCal.timeZone = destTZ
        let arrivalDay = destCal.startOfDay(for: trip.arrivalDate)

        for j in 1...totalPostDays {
            guard let dayRef = destCal.date(byAdding: .day, value: j - 1, to: arrivalDay) else { continue }
            let shiftFromDest: Double
            if j <= postArrivalShiftDays {
                let completed = shiftAtDeparture + Double(j) * effectiveShiftPerDay
                let stillNeeded = max(0, abs(delta) - completed)
                shiftFromDest = stillNeeded * shiftSign
            } else {
                shiftFromDest = 0
            }
            actions.append(contentsOf: emitDayActions(
                refDay: dayRef, timeZone: destTZ,
                profile: profile, direction: direction,
                shiftHours: shiftFromDest, phase: .postTrip(day: j)
            ))
        }

        let normalized = actions
            .map { rounded($0) }
            .sorted { $0.startsAt < $1.startsAt }

        return GeneratedPlan(
            signedDeltaHours: delta, direction: direction,
            noAdaptReason: nil, actions: normalized
        )
    }

    // MARK: - Internals

    enum Phase {
        case preTrip(day: Int, total: Int)
        case postTrip(day: Int)
    }

    private static func emitDayActions(
        refDay: Date, timeZone: TimeZone,
        profile: ProfileInput, direction: GeneratedPlan.Direction,
        shiftHours: Double, phase: Phase
    ) -> [PlannedAction] {
        var out: [PlannedAction] = []

        let bedMinutes = CircadianMath.shiftTimeOfDay(profile.habitualBedtimeMinutes, byHours: shiftHours)
        let wakeMinutes = CircadianMath.shiftTimeOfDay(profile.habitualWaketimeMinutes, byHours: shiftHours)

        let bedTime = CircadianMath.dateAtMinutes(bedMinutes, onDay: refDay, timeZone: timeZone)
        let wakeBase = CircadianMath.dateAtMinutes(wakeMinutes, onDay: refDay, timeZone: timeZone)
        let wakeTime = wakeBase <= bedTime ? wakeBase.addingTimeInterval(24 * 3600) : wakeBase

        // CBTmin = wake − chronotype-adjusted offset (Khalsa 2003; Burgess & Eastman 2005).
        // Light after CBTmin → advance (east); before CBTmin → delay (west).
        let cbtMinOffset = profile.chronotype.cbtMinHoursBeforeWake
        let cbtMin = wakeTime.addingTimeInterval(-cbtMinOffset * 3600)

        out.append(PlannedAction(
            kind: .sleep, startsAt: bedTime, endsAt: wakeTime,
            rationale: sleepRationale(phase: phase, direction: direction)
        ))

        if direction == .east {
            // Seek light: 3h window starting at CBTmin (advances clock).
            out.append(PlannedAction(
                kind: .seekLight,
                startsAt: cbtMin, endsAt: cbtMin.addingTimeInterval(3 * 3600),
                rationale: "Light after CBTmin (your circadian low point, ~2h before wake) advances your clock — the strongest eastward cue."
            ))
            // Avoid light: 3h window ending at CBTmin (pre-CBTmin is the delay zone, so avoid it).
            out.append(PlannedAction(
                kind: .avoidLight,
                startsAt: cbtMin.addingTimeInterval(-3 * 3600), endsAt: cbtMin,
                rationale: "Block light in the pre-CBTmin hours so your clock doesn't get pulled later."
            ))
            if profile.useMelatonin {
                // Melatonin PRC advance peak: ~5h before target bedtime (Burgess 2010).
                let m = bedTime.addingTimeInterval(-5 * 3600)
                out.append(PlannedAction(
                    kind: .melatonin, startsAt: m, endsAt: m,
                    rationale: "0.5 mg fast-release melatonin, 5h before bedtime — matches the advance PRC peak."
                ))
            }
            // Morning aerobic exercise also advances the clock — moderate zeitgeber (Buxton 2003).
            let exStart = wakeTime.addingTimeInterval(1 * 3600)
            out.append(PlannedAction(
                kind: .exercise, startsAt: exStart, endsAt: exStart.addingTimeInterval(2 * 3600),
                rationale: "Morning aerobic exercise nudges your clock earlier — a moderate but real zeitgeber alongside light."
            ))
        } else if direction == .west {
            // Seek light: 3h window ending at CBTmin (pre-CBTmin = delay zone).
            out.append(PlannedAction(
                kind: .seekLight,
                startsAt: cbtMin.addingTimeInterval(-3 * 3600), endsAt: cbtMin,
                rationale: "Evening light before CBTmin delays your clock — the strongest westward cue."
            ))
            // Avoid light: 3h window starting at CBTmin (post-CBTmin = advance zone, avoid for west).
            out.append(PlannedAction(
                kind: .avoidLight,
                startsAt: cbtMin, endsAt: cbtMin.addingTimeInterval(3 * 3600),
                rationale: "Block early-morning light so your clock doesn't get pulled earlier."
            ))
            // Westward melatonin: 0.5 mg on awakening helps delay the clock when the user opts in.
            // Effect is weaker than eastward melatonin (Burgess 2010) but still measurable for shifts ≥4h.
            if profile.useMelatonin && abs(shiftHours) >= 4 {
                out.append(PlannedAction(
                    kind: .melatonin, startsAt: wakeTime, endsAt: wakeTime,
                    rationale: "0.5 mg melatonin on waking — gentle delay signal. Westward melatonin is weaker than eastward but still helps."
                ))
            }
            // Late-afternoon exercise delays the clock — useful for westward.
            let exStart = bedTime.addingTimeInterval(-5 * 3600)
            out.append(PlannedAction(
                kind: .exercise, startsAt: exStart, endsAt: exStart.addingTimeInterval(2 * 3600),
                rationale: "Late-afternoon aerobic exercise nudges your clock later — supports the westward delay."
            ))
        }

        // Anchor meal — single point event at destination breakfast time. Meals entrain
        // peripheral oscillators (liver, gut) which lag the brain's master clock; eating
        // on local time speeds whole-body adaptation. (Wehrens 2017; Lewis 2020.)
        let mealTime = wakeTime.addingTimeInterval(0.75 * 3600)  // ~45 min after wake
        out.append(PlannedAction(
            kind: .meal, startsAt: mealTime, endsAt: mealTime,
            rationale: "Eat a real meal here to entrain your peripheral clocks (liver, gut) to local time."
        ))

        if profile.useCaffeine {
            // Caffeine OK: 1h after wake to 9h before bed (Burke 2015; ~5–7h half-life).
            let caffOKEnd = bedTime.addingTimeInterval(-9 * 3600)
            let caffOKStart = wakeTime.addingTimeInterval(1 * 3600)
            if caffOKEnd > caffOKStart {
                out.append(PlannedAction(
                    kind: .caffeineOK,
                    startsAt: caffOKStart, endsAt: caffOKEnd,
                    rationale: "Caffeine is fine here — still well before your target bedtime."
                ))
            }
            out.append(PlannedAction(
                kind: .caffeineAvoid,
                startsAt: caffOKEnd,
                endsAt: bedTime,
                rationale: "Avoid caffeine within 9h of bedtime — it both delays your clock and disrupts deep sleep."
            ))
        }

        return out
    }

    private static func sleepRationale(phase: Phase, direction: GeneratedPlan.Direction) -> String {
        let dir = direction == .east ? "eastward" : direction == .west ? "westward" : ""
        switch phase {
        case .preTrip(let day, let total):
            return "Pre-trip day \(day) of \(total) — shifting your sleep window \(dir)."
        case .postTrip(let day):
            return "Post-arrival day \(day) — settling into destination time."
        }
    }

    private static func rounded(_ a: PlannedAction) -> PlannedAction {
        PlannedAction(
            id: a.id, kind: a.kind,
            startsAt: CircadianMath.round(a.startsAt),
            endsAt: CircadianMath.round(a.endsAt),
            rationale: a.rationale
        )
    }
}

private extension Double {
    func formattedInt() -> String { String(Int(self)) }
}
