import Foundation

public enum Planner {

    public static let shiftPerDayHours: Double = 1.5
    public static let maxPreTripDays = 3
    public static let noAdaptThresholdHours: Double = 3
    public static let shortTripSkipThresholdHours: Double = 5
    public static let shortTripDurationHours: Double = 48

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

        let tripHours = trip.arrivalDate.timeIntervalSince(trip.departureDate) / 3600
        if tripHours < shortTripDurationHours && abs(delta) < shortTripSkipThresholdHours {
            return GeneratedPlan(
                signedDeltaHours: delta, direction: direction,
                noAdaptReason: "Short trip under \(Int(shortTripDurationHours))h — stay on your home schedule to avoid extra disruption.",
                actions: []
            )
        }

        let shiftSign: Double = (direction == .east) ? -1 : 1
        let effectiveShiftPerDay = shiftPerDayHours * profile.chronotype.shiftMultiplier(eastward: direction == .east)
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

        out.append(PlannedAction(
            kind: .sleep, startsAt: bedTime, endsAt: wakeTime,
            rationale: sleepRationale(phase: phase, direction: direction)
        ))

        if direction == .east {
            out.append(PlannedAction(
                kind: .seekLight,
                startsAt: wakeTime, endsAt: wakeTime.addingTimeInterval(2 * 3600),
                rationale: "Morning light after waking advances your body clock — the key cue going east."
            ))
            out.append(PlannedAction(
                kind: .avoidLight,
                startsAt: bedTime.addingTimeInterval(-3 * 3600), endsAt: bedTime.addingTimeInterval(-1 * 3600),
                rationale: "Dim the lights in the evening so your clock can drift earlier."
            ))
            if profile.useMelatonin {
                let m = bedTime.addingTimeInterval(-5 * 3600)
                out.append(PlannedAction(
                    kind: .melatonin, startsAt: m, endsAt: m,
                    rationale: "Low-dose melatonin (0.5 mg) ~5h before bedtime advances your clock."
                ))
            }
        } else if direction == .west {
            out.append(PlannedAction(
                kind: .seekLight,
                startsAt: bedTime.addingTimeInterval(-3 * 3600), endsAt: bedTime.addingTimeInterval(-1 * 3600),
                rationale: "Evening light delays your body clock — the key cue going west."
            ))
            out.append(PlannedAction(
                kind: .avoidLight,
                startsAt: wakeTime, endsAt: wakeTime.addingTimeInterval(2 * 3600),
                rationale: "Avoid bright morning light so your clock can drift later."
            ))
        }

        if profile.useCaffeine {
            out.append(PlannedAction(
                kind: .caffeineOK,
                startsAt: wakeTime.addingTimeInterval(1 * 3600),
                endsAt: wakeTime.addingTimeInterval(6 * 3600),
                rationale: "Caffeine is fine within this window."
            ))
            out.append(PlannedAction(
                kind: .caffeineAvoid,
                startsAt: bedTime.addingTimeInterval(-9 * 3600),
                endsAt: bedTime.addingTimeInterval(-1 * 3600),
                rationale: "Avoid caffeine within 9 hours of your target bedtime."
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
