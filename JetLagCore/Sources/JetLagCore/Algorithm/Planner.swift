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
        // Pre-trip is capped by both (a) what the protocol needs and (b) what's actually available
        // before the flight. If the user creates a trip departing tomorrow, we must not schedule
        // pre-trip actions in the past — cap at days-until-flight (rounded down) so the plan
        // begins no earlier than today.
        let now = Date()
        var calForCap = Calendar(identifier: .gregorian); calForCap.timeZone = originTZ
        let todayStartOriginTZ = calForCap.startOfDay(for: now)
        let depDayStartOriginTZ = calForCap.startOfDay(for: trip.departureDate)
        let availablePreTripDays = max(0, calForCap.dateComponents([.day],
                                                                    from: todayStartOriginTZ,
                                                                    to: depDayStartOriginTZ).day ?? 0)
        let neededPreTripDays = Int(ceil(abs(delta) / effectiveShiftPerDay))
        let preTripDays = min(neededPreTripDays, maxPreTripDays, availablePreTripDays)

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

        // In-flight guidance — Burgess (2011) protocol, anchored to DEPARTURE-TZ CBTmin
        // (the body's clock during flight is still on home time; PRC math anchors there).
        // Two windows: 4h BEFORE CBTmin and 4h AFTER CBTmin.
        //   Westward (delay): seek light pre-CBTmin, SLEEP/avoid-light post-CBTmin
        //   Eastward (advance): SLEEP/avoid-light pre-CBTmin, seek light post-CBTmin
        // Refs: Burgess 2011 (Behav. Treatments for Sleep Disorders, Ch. 16);
        //       Roach & Sargent 2019 (Frontiers in Physiology) confirms departure-tz anchor;
        //       Lockley/Timeshifter principle: sleep = darkness — avoid-light is best executed by sleeping.
        let flightDuration = trip.arrivalDate.timeIntervalSince(trip.departureDate)
        if flightDuration >= 4 * 3600 {
            // Find the CBTmin instance most relevant to the flight: pick whichever of
            // wake-on-departure-day or wake-on-day-after lands closest to the flight midpoint.
            let depDayStart = cal.startOfDay(for: trip.departureDate)
            let cbtCandidates: [Date] = (0...2).compactMap { (offset: Int) -> Date? in
                guard let day = cal.date(byAdding: Calendar.Component.day, value: offset, to: depDayStart) else { return nil }
                let wake = CircadianMath.dateAtMinutes(profile.habitualWaketimeMinutes, onDay: day, timeZone: originTZ)
                return wake.addingTimeInterval(-profile.chronotype.cbtMinHoursBeforeWake * 3600)
            }
            let mid = trip.departureDate.addingTimeInterval(flightDuration / 2)
            let depCBTmin = cbtCandidates.min(by: { abs($0.timeIntervalSince(mid)) < abs($1.timeIntervalSince(mid)) })
                ?? trip.departureDate.addingTimeInterval(flightDuration / 2)

            // Burgess 4h windows; clip to the flight envelope.
            let preCbtRaw  = (start: depCBTmin.addingTimeInterval(-4 * 3600), end: depCBTmin)
            let postCbtRaw = (start: depCBTmin,                                end: depCBTmin.addingTimeInterval(4 * 3600))
            let preCbt  = CircadianMath.clipWindow(start: preCbtRaw.start,  end: preCbtRaw.end,
                                                   toStart: trip.departureDate, toEnd: trip.arrivalDate)
            let postCbt = CircadianMath.clipWindow(start: postCbtRaw.start, end: postCbtRaw.end,
                                                   toStart: trip.departureDate, toEnd: trip.arrivalDate)

            let minWindow: TimeInterval = 45 * 60  // skip slivers shorter than 45 min

            let cbtTimeStr = inFlightTimeString(depCBTmin, in: originTZ)

            if direction == .west {
                // Pre-CBTmin → seek light (delay-promoting)
                if let w = preCbt, w.end.timeIntervalSince(w.start) >= minWindow {
                    actions.append(PlannedAction(
                        kind: .seekLight, startsAt: w.start, endsAt: w.end,
                        rationale: "Light in the 4h before your body's CBTmin (~\(cbtTimeStr) origin time) is the strongest delay cue. Open the window shade, use cabin light, stay awake. (Burgess 2011)"
                    ))
                }
                // Post-CBTmin → SLEEP (avoid light protects the delay shift)
                if let w = postCbt, w.end.timeIntervalSince(w.start) >= minWindow {
                    actions.append(PlannedAction(
                        kind: .nap, startsAt: w.start, endsAt: w.end,
                        rationale: "After CBTmin, light would advance your clock — wrong direction for west. Sleep here (eyemask, dark cabin) so the only cue is darkness, protecting the delay shift you just earned. (Burgess 2011)"
                    ))
                    if profile.useCaffeine {
                        actions.append(PlannedAction(
                            kind: .caffeineAvoid,
                            startsAt: w.start.addingTimeInterval(-4 * 3600),
                            endsAt: w.end,
                            rationale: "Skip caffeine in the 4h leading into your in-flight sleep window — half-life is ~5–7h."
                        ))
                    }
                }
            } else if direction == .east {
                // Mirror: pre-CBTmin → SLEEP (avoid pre-CBTmin light = no delay-pull)
                if let w = preCbt, w.end.timeIntervalSince(w.start) >= minWindow {
                    actions.append(PlannedAction(
                        kind: .nap, startsAt: w.start, endsAt: w.end,
                        rationale: "Sleep here — eyemask, dark cabin. Light in the 4h before CBTmin would delay you (wrong direction for east). Sleep is the most reliable form of darkness in flight. (Burgess 2011)"
                    ))
                    if profile.useCaffeine {
                        actions.append(PlannedAction(
                            kind: .caffeineAvoid,
                            startsAt: w.start.addingTimeInterval(-4 * 3600),
                            endsAt: w.end,
                            rationale: "Skip caffeine in the 4h leading into your in-flight sleep window — half-life is ~5–7h."
                        ))
                    }
                }
                // Post-CBTmin → seek light (advance-promoting)
                if let w = postCbt, w.end.timeIntervalSince(w.start) >= minWindow {
                    actions.append(PlannedAction(
                        kind: .seekLight, startsAt: w.start, endsAt: w.end,
                        rationale: "Light in the 4h after CBTmin advances your clock — exactly what east needs. Open the shade, cabin lights on. (Burgess 2011)"
                    ))
                    if profile.useCaffeine {
                        actions.append(PlannedAction(
                            kind: .caffeineOK, startsAt: w.start, endsAt: w.end,
                            rationale: "Caffeine is helpful here — it reinforces the wake signal and supports the eastward advance."
                        ))
                    }
                }
            }

            // Outside the PRC windows but still on a long flight: flexible rest.
            // Walk the flight envelope minus the two emitted windows; any uncovered chunk
            // > 90 min becomes a .sleepIfPossible (no clock-shift effect, but real sleep debt benefit).
            let coveredWindows: [(Date, Date)] = [preCbt, postCbt].compactMap { $0.map { ($0.start, $0.end) } }
            let gaps = uncoveredGaps(in: trip.departureDate...trip.arrivalDate, removing: coveredWindows)
            for gap in gaps where gap.end.timeIntervalSince(gap.start) >= 90 * 60 {
                actions.append(PlannedAction(
                    kind: .sleepIfPossible, startsAt: gap.start, endsAt: gap.end,
                    rationale: "Outside the PRC-relevant windows. Sleeping here doesn't shift your clock either way, but real rest helps with sleep debt — close your eyes if you can."
                ))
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

        // Per-day light/dark windows: 4h either side of CBTmin (Burgess 2011, citing Revell & Eastman 2005).
        if direction == .east {
            // Seek light: 4h window starting at CBTmin (advances clock).
            out.append(PlannedAction(
                kind: .seekLight,
                startsAt: cbtMin, endsAt: cbtMin.addingTimeInterval(4 * 3600),
                rationale: "Light in the 4h after CBTmin (your circadian low point, ~3h before wake) advances your clock — the strongest eastward cue. (Burgess 2011)"
            ))
            // Avoid light: 4h window ending at CBTmin (pre-CBTmin is the delay zone, so avoid it).
            out.append(PlannedAction(
                kind: .avoidLight,
                startsAt: cbtMin.addingTimeInterval(-4 * 3600), endsAt: cbtMin,
                rationale: "Block light in the 4h before CBTmin so your clock doesn't get pulled later. (Burgess 2011)"
            ))
            if profile.useMelatonin {
                // Melatonin PRC advance peak: 0.5 mg, 10h before CBTmin = ~5h before target bedtime (Burgess 2011, Revell 2006).
                let m = bedTime.addingTimeInterval(-5 * 3600)
                out.append(PlannedAction(
                    kind: .melatonin, startsAt: m, endsAt: m,
                    rationale: "0.5 mg fast-release melatonin, ~10h before CBTmin (= ~5h before bedtime) — matches the advance PRC peak. (Burgess 2011)"
                ))
            }
            // Morning aerobic exercise also advances the clock — moderate zeitgeber (Buxton 2003).
            let exStart = wakeTime.addingTimeInterval(1 * 3600)
            out.append(PlannedAction(
                kind: .exercise, startsAt: exStart, endsAt: exStart.addingTimeInterval(2 * 3600),
                rationale: "Morning aerobic exercise nudges your clock earlier — a moderate but real zeitgeber alongside light."
            ))
        } else if direction == .west {
            // Seek light: 4h window ending at CBTmin (pre-CBTmin = delay zone).
            out.append(PlannedAction(
                kind: .seekLight,
                startsAt: cbtMin.addingTimeInterval(-4 * 3600), endsAt: cbtMin,
                rationale: "Light in the 4h before CBTmin delays your clock — the strongest westward cue. (Burgess 2011)"
            ))
            // Avoid light: 4h window starting at CBTmin (post-CBTmin = advance zone, avoid for west).
            out.append(PlannedAction(
                kind: .avoidLight,
                startsAt: cbtMin, endsAt: cbtMin.addingTimeInterval(4 * 3600),
                rationale: "Block early-morning light so your clock doesn't get pulled earlier. (Burgess 2011)"
            ))
            // Westward melatonin: optional, evidence base weaker than for east.
            // Burgess 2011: "It is not yet known if phase delays in response to bright light can be
            // further increased with melatonin." We emit on opt-in for large shifts but flag uncertainty.
            if profile.useMelatonin && abs(shiftHours) >= 4 {
                out.append(PlannedAction(
                    kind: .melatonin, startsAt: wakeTime, endsAt: wakeTime,
                    rationale: "Optional. 0.5 mg on waking. Note: Burgess (2011) flags westward melatonin as uncertain — light is the proven cue here. Skip if you'd rather not."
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

    private static func inFlightTimeString(_ date: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    private static func uncoveredGaps(
        in envelope: ClosedRange<Date>,
        removing covered: [(Date, Date)]
    ) -> [(start: Date, end: Date)] {
        let sorted = covered
            .map { (max($0.0, envelope.lowerBound), min($0.1, envelope.upperBound)) }
            .filter { $0.0 < $0.1 }
            .sorted { $0.0 < $1.0 }
        var cursor = envelope.lowerBound
        var out: [(Date, Date)] = []
        for w in sorted {
            if cursor < w.0 { out.append((cursor, w.0)) }
            cursor = max(cursor, w.1)
        }
        if cursor < envelope.upperBound { out.append((cursor, envelope.upperBound)) }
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
