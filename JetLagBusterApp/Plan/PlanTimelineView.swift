import SwiftUI
import SwiftData
import JetLagCore
import PhosphorSwift

struct PlanTimelineView: View {
    let trip: TripModel
    @State private var selected: PlanActionModel?
    @State private var now = Date()
    @State private var showWhy = false
    @State private var showFlight = false

    var body: some View {
        ZStack {
            Tokens.bgBase.ignoresSafeArea()
            if trip.actions.isEmpty {
                emptyPlanState
            } else {
                content
            }
        }
        .navigationTitle(trip.destinationCity)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Tokens.bgBase, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showWhy = true } label: {
                    Ph.flask.bold.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 22, height: 22)
                        .foregroundStyle(Tokens.accent)
                }
                .accessibilityLabel("Why this plan")
            }
        }
        .sheet(item: $selected) { action in
            ActionDetailSheet(action: action, trip: trip)
                .presentationDetents([.medium, .large])
                .presentationBackground(Tokens.bgElev1)
        }
        .sheet(isPresented: $showWhy) {
            WhyThisPlanSheet(trip: trip)
                .presentationDetents([.large])
                .presentationBackground(Tokens.bgElev1)
        }
        .sheet(isPresented: $showFlight) {
            FlightDetailsSheet(trip: trip)
                .presentationDetents([.medium, .large])
                .presentationBackground(Tokens.bgElev1)
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now = $0 }
    }

    private var emptyPlanState: some View {
        VStack(spacing: Tokens.s4) {
            Ph.checkCircle.fill.resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 64, height: 64)
                .foregroundStyle(Tokens.success)
            Text("No plan needed")
                .font(Tokens.title)
                .foregroundStyle(Tokens.textPrimary)
            Text("Your destination is close enough to home that jet lag shouldn't hit you.")
                .font(Tokens.body)
                .foregroundStyle(Tokens.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Tokens.s8)
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                if let badge = planStartBadge {
                    Text(badge)
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.accent)
                        .tracking(0.6)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, Tokens.s3)
                        .padding(.horizontal, Tokens.s4)
                        .background(
                            Capsule()
                                .fill(Tokens.accentSoft.opacity(0.6))
                                .overlay(Capsule().stroke(Tokens.accent.opacity(0.25), lineWidth: 1))
                        )
                        .padding(.horizontal, Tokens.s4)
                        .padding(.top, Tokens.s3)
                        .padding(.bottom, Tokens.s2)
                }
                ForEach(dayModelsWithActions, id: \.0.date) { day, actions in
                    Section {
                        HourStripView(
                            day: day,
                            trip: trip,
                            actions: actions,
                            now: now,
                            onTap: { selected = $0 },
                            onFlightTap: { showFlight = true }
                        )
                    } header: {
                        DayBandRow(day: day, trip: trip)
                            .id(day.date)
                    }
                }
            }
            .padding(.bottom, Tokens.s12)
        }
    }

    /// "Plan starts in 3 days · Mon, Apr 22" — only shown if the first action is in the future.
    private var planStartBadge: String? {
        guard let firstAction = trip.actions.min(by: { $0.startsAt < $1.startsAt }) else { return nil }
        let now = Date()
        guard firstAction.startsAt > now else { return nil }
        let originTZ = TimeZone(identifier: trip.originTZ) ?? .current
        var cal = Calendar(identifier: .gregorian); cal.timeZone = originTZ
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now),
                                       to: cal.startOfDay(for: firstAction.startsAt)).day ?? 0
        let f = DateFormatter(); f.dateFormat = "EEE, MMM d"; f.timeZone = originTZ
        let dateStr = f.string(from: firstAction.startsAt)
        switch days {
        case 0: return "PLAN STARTS LATER TODAY"
        case 1: return "PLAN STARTS TOMORROW · \(dateStr.uppercased())"
        default: return "PLAN STARTS IN \(days) DAYS · \(dateStr.uppercased())"
        }
    }

    private var firstInterestingDay: DayModel? {
        if let today = dayModelsWithActions.first(where: { Calendar.current.isDateInToday($0.0.date) }) {
            return today.0
        }
        return dayModelsWithActions.first?.0
    }

    // MARK: - Day assembly

    struct DayModel: Hashable {
        let date: Date
        let displayTZ: TimeZone
        let destTZ: TimeZone
        let isPostArrival: Bool
    }

    var dayModelsWithActions: [(DayModel, [PlanActionModel])] {
        let originTZ = TimeZone(identifier: trip.originTZ) ?? .current
        let destTZ = TimeZone(identifier: trip.destinationTZ) ?? .current
        var originCal = Calendar(identifier: .gregorian); originCal.timeZone = originTZ
        var destCal = Calendar(identifier: .gregorian); destCal.timeZone = destTZ

        struct Bucket { let model: DayModel; var actions: [PlanActionModel] }
        var map: [String: Bucket] = [:]

        func registerDay(day: Date, tz: TimeZone, isPost: Bool) {
            let key = "\(tz.identifier)|\(Int(day.timeIntervalSince1970))"
            if map[key] == nil {
                map[key] = Bucket(
                    model: DayModel(date: day, displayTZ: tz, destTZ: destTZ, isPostArrival: isPost),
                    actions: []
                )
            }
        }

        for action in trip.actions {
            let mid = Date(timeIntervalSince1970: (action.startsAt.timeIntervalSince1970 + action.endsAt.timeIntervalSince1970) / 2)
            let isPost = mid >= trip.arrivalDate
            let tz = isPost ? destTZ : originTZ
            let cal = isPost ? destCal : originCal

            let startDay = cal.startOfDay(for: action.startsAt)
            let endDay = cal.startOfDay(for: action.endsAt)
            var day = startDay
            while day <= endDay {
                let key = "\(tz.identifier)|\(Int(day.timeIntervalSince1970))"
                if var bucket = map[key] {
                    bucket.actions.append(action)
                    map[key] = bucket
                } else {
                    let model = DayModel(date: day, displayTZ: tz, destTZ: destTZ, isPostArrival: isPost)
                    map[key] = Bucket(model: model, actions: [action])
                }
                guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }

        // Ensure the flight day(s) are represented even if no actions fall on them exactly.
        let depDay = originCal.startOfDay(for: trip.departureDate)
        registerDay(day: depDay, tz: originTZ, isPost: false)
        let arrDay = destCal.startOfDay(for: trip.arrivalDate)
        registerDay(day: arrDay, tz: destTZ, isPost: true)

        // Drop any day that has fully passed — only show today and forward. A day is
        // "passed" if its end is strictly before now in its display TZ.
        let now = Date()
        return map.values
            .filter { bucket in
                var cal = Calendar(identifier: .gregorian); cal.timeZone = bucket.model.displayTZ
                let endOfDay = cal.date(byAdding: .day, value: 1, to: bucket.model.date) ?? bucket.model.date
                return endOfDay > now
            }
            .map { ($0.model, $0.actions.sorted { $0.startsAt < $1.startsAt }) }
            .sorted { $0.0.date < $1.0.date }
    }
}

// MARK: - Trip Summary Header (with animated airplane)

private struct TripSummaryHeader: View {
    let trip: TripModel

    private var signedDeltaHours: Double {
        guard let originTZ = TimeZone(identifier: trip.originTZ),
              let destTZ = TimeZone(identifier: trip.destinationTZ) else { return 0 }
        return CircadianMath.signedDelta(
            originTZ: originTZ, destinationTZ: destTZ,
            departureDate: trip.departureDate, arrivalDate: trip.arrivalDate
        )
    }

    private var deltaLabel: String {
        let h = Int(signedDeltaHours.rounded())
        if abs(h) < 1 { return "No shift" }
        return "\(h > 0 ? "+" : "")\(h)h \(h > 0 ? "east" : "west")"
    }

    private var flightDuration: String {
        let secs = Int(trip.arrivalDate.timeIntervalSince(trip.departureDate))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    private var depTime: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        f.timeZone = TimeZone(identifier: trip.originTZ) ?? .current
        return f.string(from: trip.departureDate)
    }

    private var arrTime: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        f.timeZone = TimeZone(identifier: trip.destinationTZ) ?? .current
        return f.string(from: trip.arrivalDate)
    }

    var body: some View {
        ZStack {
            // Sky gradient background — entire hero
            LinearGradient(
                colors: [
                    Color(red: 0.92, green: 0.93, blue: 0.97),
                    Color(red: 0.86, green: 0.88, blue: 0.94)
                ],
                startPoint: .top, endPoint: .bottom
            )

            // Decorative clouds
            HStack {
                CloudShape().fill(.white)
                    .frame(width: 130, height: 26)
                    .offset(x: -24, y: -60)
                Spacer()
                CloudShape().fill(.white)
                    .frame(width: 90, height: 22)
                    .offset(x: 14, y: -30)
            }
            .padding(.horizontal, Tokens.s4)

            // Dotted arc + static airplane at apex
            GeometryReader { geo in
                FlightPath()
                    .stroke(
                        Tokens.textTertiary.opacity(0.55),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [2, 6])
                    )
                    .frame(width: geo.size.width - 48, height: 90)
                    .offset(x: 24, y: 16)

                AirplaneIllustration()
                    .fill(Tokens.textPrimary)
                    .frame(width: 30, height: 30)
                    .rotationEffect(.degrees(-14))
                    .position(x: geo.size.width * 0.5, y: 34)
            }
            .frame(height: 120)
            .allowsHitTesting(false)

            // Trip info overlay (bottom of hero, inside clouds section)
            VStack(spacing: Tokens.s3) {
                Spacer()
                HStack(alignment: .center, spacing: Tokens.s3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trip.originIATA)
                            .font(Tokens.displaySerif)
                            .foregroundStyle(Tokens.textPrimary)
                        Text(depTime)
                            .font(Tokens.mono)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 2) {
                        Text(flightDuration)
                            .font(Tokens.captionStrong)
                            .foregroundStyle(Tokens.textSecondary)
                        Rectangle()
                            .fill(Tokens.borderStrong.opacity(0.6))
                            .frame(height: 1)
                            .frame(width: 64)
                        if let code = trip.flightCode {
                            Text(code)
                                .font(Tokens.captionStrong)
                                .foregroundStyle(Tokens.accent)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(trip.destinationIATA)
                            .font(Tokens.displaySerif)
                            .foregroundStyle(Tokens.textPrimary)
                        Text(arrTime)
                            .font(Tokens.mono)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }

                HStack(spacing: 6) {
                    Ph.clock.bold.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 12, height: 12)
                        .foregroundStyle(Tokens.textSecondary)
                    Text(deltaLabel)
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.textPrimary)
                }
                .padding(.horizontal, Tokens.s3)
                .padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(0.85)))
                .overlay(Capsule().stroke(Tokens.border, lineWidth: 1))
            }
            .padding(.horizontal, Tokens.s5)
            .padding(.bottom, Tokens.s4)
            .padding(.top, Tokens.s8)
        }
        .frame(height: 240)
    }
}

private struct FlightPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height * 0.75))
        p.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.25),
            control: CGPoint(x: rect.width * 0.5, y: 0)
        )
        return p
    }
}

// MARK: - Day band

private struct DayBandRow: View {
    let day: PlanTimelineView.DayModel
    let trip: TripModel

    var body: some View {
        HStack {
            Text(dayLabel)
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textPrimary)
            Spacer()
            if let marker = specialMarker {
                HStack(spacing: 4) {
                    marker.icon
                        .resizable().aspectRatio(contentMode: .fit)
                        .frame(width: 12, height: 12)
                    Text(marker.label)
                }
                .font(Tokens.caption)
                .foregroundStyle(Tokens.textSecondary)
            }
            Spacer(minLength: 0)
            Text(destLabel)
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textTertiary)
        }
        .padding(.horizontal, Tokens.s4)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                Tokens.bgBand
                HatchPattern()
                    .fill(Tokens.bgHatch)
                    .opacity(0.4)
            }
        )
    }

    private var dayLabel: String {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        f.timeZone = day.displayTZ
        return f.string(from: day.date)
    }

    private var destLabel: String {
        let f = DateFormatter()
        f.dateFormat = "h a"
        f.timeZone = day.destTZ
        return "\(destCity) \(f.string(from: day.date))"
    }

    private var destCity: String {
        trip.destinationCity
            .split(separator: " ").first.map(String.init) ?? trip.destinationIATA
    }

    struct Marker { let icon: Image; let label: String }

    private var specialMarker: Marker? {
        let cal = Calendar(identifier: .gregorian)
        var originCal = cal; originCal.timeZone = TimeZone(identifier: trip.originTZ) ?? .current
        var destCal = cal; destCal.timeZone = TimeZone(identifier: trip.destinationTZ) ?? .current

        let depDay = originCal.startOfDay(for: trip.departureDate)
        let arrDay = destCal.startOfDay(for: trip.arrivalDate)

        if day.date == depDay && !day.isPostArrival {
            return Marker(icon: Ph.airplaneTakeoff.bold, label: "Departure")
        }
        if day.date == arrDay && day.isPostArrival {
            return Marker(icon: Ph.airplaneLanding.bold, label: "Arrival")
        }
        return nil
    }
}

private struct HatchPattern: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let spacing: CGFloat = 8
        var x: CGFloat = -rect.height
        while x < rect.width {
            p.move(to: CGPoint(x: x, y: rect.height))
            p.addLine(to: CGPoint(x: x + rect.height, y: 0))
            x += spacing
        }
        return p.strokedPath(StrokeStyle(lineWidth: 1))
    }
}

// MARK: - Hour strip with flight visualization

private struct HourStripView: View {
    let day: PlanTimelineView.DayModel
    let trip: TripModel
    let actions: [PlanActionModel]
    let now: Date
    let onTap: (PlanActionModel) -> Void
    let onFlightTap: () -> Void

    private let sideColumnWidth: CGFloat = 54

    fileprivate struct SolarMarker: Hashable {
        let date: Date
        let icon: String
        let label: String
    }

    private var hourRange: (start: Int, end: Int) {
        let dayStart = day.date
        var candidates: [Int] = []
        let hourOf = { (d: Date) -> Int in
            Int((max(d, dayStart).timeIntervalSince(dayStart) / 3600).rounded(.down))
        }
        for a in actions {
            candidates.append(hourOf(a.startsAt))
            candidates.append(hourOf(a.endsAt) + 1)
        }
        // If this day contains the flight, include flight hours too
        if flightSpansThisDay {
            candidates.append(hourOf(flightStart))
            candidates.append(hourOf(flightEnd) + 1)
        }
        if candidates.isEmpty { return (8, 22) }
        let low = max(0, (candidates.min() ?? 0) - 1)
        let high = min(24, (candidates.max() ?? 24) + 1)
        return (low, high)
    }

    private var visibleHourCount: Int { hourRange.end - hourRange.start }
    private var stripHeight: CGFloat { CGFloat(visibleHourCount) * Tokens.hourHeight }

    private var dayStart: Date { day.date }
    private var dayEnd: Date { dayStart.addingTimeInterval(24 * 3600) }
    private var flightStart: Date { max(trip.departureDate, dayStart) }
    private var flightEnd: Date { min(trip.arrivalDate, dayEnd) }
    private var flightSpansThisDay: Bool {
        trip.departureDate < dayEnd && trip.arrivalDate > dayStart
    }

    var body: some View {
        GeometryReader { geo in
            // Single hour-number column on the LEFT only. Flight pill stays on its own right-side
            // lane when this day contains the flight; otherwise pills occupy the full remaining width.
            let flightLaneWidth: CGFloat = flightSpansThisDay ? (Tokens.pillLaneWidth + 8) : 0
            let leftWidth = sideColumnWidth
            let rightPad: CGFloat = 12  // small breathing room on the right edge
            let timelineWidth = geo.size.width - leftWidth - rightPad - flightLaneWidth
            let centerX = leftWidth + timelineWidth / 2

            ZStack(alignment: .topLeading) {
                // Continuous sky gradient behind the whole strip — flows smoothly across all hours
                // (not bound to per-row cells). Stars sprinkle on the night portion.
                SkyGradientLayer(
                    day: day,
                    hourStart: hourRange.start,
                    hourCount: visibleHourCount,
                    height: stripHeight,
                    width: geo.size.width
                )

                HourGrid(
                    sideWidth: leftWidth,
                    day: day,
                    hourStart: hourRange.start,
                    hourCount: visibleHourCount,
                    originTZ: TimeZone(identifier: trip.originTZ) ?? .current
                )

                // Flight pill on its own right-side lane (outside the action pill zone)
                if flightSpansThisDay {
                    Button(action: onFlightTap) {
                        FlightPill(
                            startY: y(for: flightStart),
                            endY: y(for: flightEnd),
                            showTakeoff: trip.departureDate >= dayStart,
                            showLanding: trip.arrivalDate <= dayEnd,
                            flightLabel: flightPillLabel
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(width: Tokens.pillLaneWidth)
                    .position(
                        x: geo.size.width - rightPad - (flightLaneWidth / 2),
                        y: (y(for: flightStart) + y(for: flightEnd)) / 2
                    )
                }

                // Sunrise / sunset markers — prominent inline icon + small uppercase label,
                // backed by a thin dashed line spanning the timeline so the eye catches it
                // at a glance. Color: warm sunrise orange so it never blends into a pill.
                ForEach(solarMarkers, id: \.self) { marker in
                    let solarColor = Color(red: 0.94, green: 0.58, blue: 0.27)
                    HStack(spacing: 6) {
                        Image(systemName: marker.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(solarColor)
                        Text(marker.label.uppercased())
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .foregroundStyle(solarColor)
                            .tracking(0.7)
                        Rectangle()
                            .fill(solarColor.opacity(0.55))
                            .frame(height: 1)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.leading, 6)
                    .padding(.trailing, 14)
                    .position(x: geo.size.width / 2, y: y(for: marker.date))
                    .accessibilityLabel(marker.label)
                }

                // Action pills (center, never overlapping flight lane)
                ForEach(actionsForDay) { pillModel in
                    ActionPill(pillModel: pillModel, onTap: { onTap(pillModel.action) })
                        .frame(width: Tokens.pillLaneWidth)
                        .position(
                            x: centerX + pillModel.xOffset,
                            y: pillModel.yMid
                        )
                }

                // Now line
                if let y = nowLineY {
                    Rectangle()
                        .fill(Tokens.accent.opacity(0.8))
                        .frame(height: 1.5)
                        .frame(maxWidth: .infinity)
                        .position(x: geo.size.width / 2, y: y)
                    Circle()
                        .fill(Tokens.accent)
                        .frame(width: 8, height: 8)
                        .position(x: leftWidth, y: y)
                }
            }
            .frame(height: stripHeight)
        }
        .frame(height: stripHeight)
    }

    private var flightPillLabel: String {
        trip.flightCode ?? "Flight"
    }

    private func y(for date: Date) -> CGFloat {
        let clamped = min(max(date, dayStart), dayEnd)
        let hour = clamped.timeIntervalSince(dayStart) / 3600
        return CGFloat(hour - Double(hourRange.start)) * Tokens.hourHeight
    }

    struct PillModel: Identifiable {
        let id: String
        let action: PlanActionModel
        let yStart: CGFloat
        let yEnd: CGFloat
        let xOffset: CGFloat
        var yMid: CGFloat { (yStart + yEnd) / 2 }
        var height: CGFloat { max(40, yEnd - yStart) }
    }

    private var actionsForDay: [PillModel] {
        // Dynamic lane allocation: scan actions in chronological order; for each, find
        // the FIRST lane whose existing spans don't overlap, otherwise create a new lane.
        // Lanes are then centered around the timeline midline so even 4+ overlapping
        // pills fan out symmetrically without ever touching.
        let sorted = actions.sorted { $0.startsAt < $1.startsAt }

        // Inflate each span generously so even a 1-pixel visual touch pushes a pill into
        // its own lane. 30 minutes is enough that adjacent windows always get separate lanes.
        let padding: TimeInterval = 30 * 60

        var lanes: [[(Date, Date)]] = []   // each lane is a list of clipped spans
        var laneOf: [Int] = []             // index aligned with `sorted`

        for action in sorted {
            let rawSpan = (max(action.startsAt, dayStart), min(action.endsAt, dayEnd))
            let paddedSpan = (rawSpan.0.addingTimeInterval(-padding),
                              rawSpan.1.addingTimeInterval( padding))
            var assigned = -1
            for (i, lane) in lanes.enumerated() {
                let conflict = lane.contains { existing in
                    !(paddedSpan.1 <= existing.0 || paddedSpan.0 >= existing.1)
                }
                if !conflict {
                    assigned = i
                    break
                }
            }
            if assigned == -1 {
                assigned = lanes.count
                lanes.append([])
            }
            lanes[assigned].append(paddedSpan)
            laneOf.append(assigned)
        }

        let totalLanes = max(1, lanes.count)
        // Center-to-center spacing > pill width + clear gap, so adjacent pills can never visually kiss.
        let spacing: CGFloat = Tokens.pillLaneWidth + 16
        // Center the lanes around 0. For odd count, middle lane sits at 0; for even count,
        // they straddle 0.
        let centerIdx = Double(totalLanes - 1) / 2.0

        return zip(sorted, laneOf).map { (action, laneIdx) in
            let offset = CGFloat(Double(laneIdx) - centerIdx) * spacing
            return PillModel(
                id: "\(action.id)-\(Int(dayStart.timeIntervalSince1970))",
                action: action,
                yStart: y(for: action.startsAt),
                yEnd: y(for: action.endsAt),
                xOffset: offset
            )
        }
    }

    /// Approximate sunrise/sunset for the *day's display TZ* — i.e. where the user
    /// physically is on this day (origin pre-trip, destination post-arrival). Without
    /// lat/long we use a temperate-northern seasonal estimate, accurate to ±45 min for
    /// most lived-in latitudes; the marker is "expect the sun around here" not precise.
    private var solarMarkers: [SolarMarker] {
        let tz = day.displayTZ
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let dayStartDest = cal.startOfDay(for: day.date)
        let month = cal.component(.month, from: dayStartDest)
        let (sunriseHour, sunsetHour): (Double, Double)
        switch month {
        case 12, 1, 2:  (sunriseHour, sunsetHour) = (7.25, 17.00)  // winter
        case 3, 4, 10, 11: (sunriseHour, sunsetHour) = (6.45, 18.20) // spring/fall
        default:        (sunriseHour, sunsetHour) = (5.85, 19.45)  // summer (May–Sep)
        }
        let sunrise = dayStartDest.addingTimeInterval(sunriseHour * 3600)
        let sunset  = dayStartDest.addingTimeInterval(sunsetHour * 3600)
        // Only emit markers that fall inside the visible strip's day envelope.
        var out: [SolarMarker] = []
        if sunrise >= dayStart && sunrise <= dayEnd {
            out.append(SolarMarker(date: sunrise, icon: "sun.horizon.fill", label: "Sunrise"))
        }
        if sunset >= dayStart && sunset <= dayEnd {
            out.append(SolarMarker(date: sunset, icon: "sun.horizon", label: "Sunset"))
        }
        return out
    }

    private var nowLineY: CGFloat? {
        guard now >= dayStart && now < dayEnd else { return nil }
        let y = y(for: now)
        guard y >= 0 && y <= stripHeight else { return nil }
        return y
    }
}

// MARK: - Flight pill (explicit, center-lane)

private struct FlightPill: View {
    let startY: CGFloat
    let endY: CGFloat
    let showTakeoff: Bool
    let showLanding: Bool
    let flightLabel: String

    private var height: CGFloat { max(60, endY - startY) }

    var body: some View {
        let skyBlue = Color(red: 0.82, green: 0.88, blue: 0.96)
        let skyStroke = Color(red: 0.55, green: 0.68, blue: 0.88)

        ZStack {
            // Main pill body — sky blue striped
            Capsule()
                .fill(skyBlue)
                .overlay(
                    Capsule()
                        .stroke(skyStroke, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                )
                .frame(width: Tokens.pillLaneWidth, height: height)

            VStack(spacing: 6) {
                if showTakeoff {
                    Ph.airplaneTakeoff.fill.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 18, height: 18)
                        .foregroundStyle(skyStroke)
                        .padding(.top, 6)
                }
                Spacer()
                Text(flightLabel)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(skyStroke)
                    .rotationEffect(.degrees(-90))
                    .fixedSize()
                Spacer()
                if showLanding {
                    Ph.airplaneLanding.fill.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 18, height: 18)
                        .foregroundStyle(skyStroke)
                        .padding(.bottom, 6)
                }
            }
            .frame(width: Tokens.pillLaneWidth, height: height)
        }
    }
}

// MARK: - Hour grid

private struct HourGrid: View {
    let sideWidth: CGFloat
    let day: PlanTimelineView.DayModel
    let hourStart: Int
    let hourCount: Int
    let originTZ: TimeZone

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<hourCount, id: \.self) { i in
                let hour = hourStart + i
                let moment = momentFor(hour: hour)
                HStack(spacing: 0) {
                    // Single column on the LEFT — the local time at the user's current
                    // location for this day (originTZ pre-trip, destTZ post-arrival).
                    // The day band's destination chip provides the cross-tz anchor when needed.
                    Text(hourLabel(moment, timeZone: day.displayTZ))
                        .font(Tokens.hourLabel)
                        .foregroundStyle(Tokens.textTertiary)
                        .frame(width: sideWidth, alignment: .leading)
                        .padding(.leading, Tokens.s4)
                    Rectangle().fill(Tokens.border).frame(height: 1)
                }
                .frame(height: Tokens.hourHeight, alignment: .top)
            }
        }
    }

    /// Anchored to the day's displayTZ midnight, so hours slide visually with the
    /// user's current location. Both columns then reformat the same moment in
    /// origin (left) and destination (right) time zones.
    private func momentFor(hour: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = day.displayTZ
        return cal.date(byAdding: .hour, value: hour, to: day.date) ?? day.date
    }

    private func hourLabel(_ moment: Date, timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.dateFormat = "ha"
        return f.string(from: moment).lowercased()
    }
}

/// Background daylight tint per hour — sunrise orange, midday blue, dusk violet, night navy.
/// Reads the destination time zone so the user instinctively maps "what's the sky doing there".
enum DaylightTint {
    static func color(at moment: Date, timeZone: TimeZone) -> Color {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let h = Double(cal.component(.hour, from: moment)) +
                Double(cal.component(.minute, from: moment)) / 60.0

        // Naturalistic sky gradient — colors picked to resemble actual photographed skies.
        // Sunrise and sunset share the same warm hue family so they read as one continuous
        // bleed (mauve → rose → peach → glow → haze) instead of jumping between bands.
        // Day and night hours are nearly self-similar so the eye reads "midday is midday".
        return interpolate(stops: skyStops, at: h)
    }

    /// Soft watercolor palette — soothing, light, low-chroma. Same warm peach for sunrise
    /// AND sunset (one continuous wash). Pale lavender for night so it stays gentle, not
    /// inky. Daylight is barely-there cream. Only 6 stops; LinearGradient handles smoothness.
    static let skyStops: [(Double, Color)] = [
        (0.0,  Color(red: 0.74, green: 0.76, blue: 0.86)),   // soft pale lavender (night, not inky)
        (6.0,  Color(red: 0.92, green: 0.84, blue: 0.84)),   // dawn — cool→warm bridge
        (7.5,  Color(red: 0.99, green: 0.86, blue: 0.78)),   // pale peach sunrise
        (13.0, Color(red: 1.00, green: 0.97, blue: 0.93)),   // almost-cream daylight
        (18.0, Color(red: 0.99, green: 0.86, blue: 0.78)),   // pale peach sunset (SAME hue as sunrise)
        (20.5, Color(red: 0.86, green: 0.80, blue: 0.86)),   // dusk — warm→cool bridge
        (24.0, Color(red: 0.74, green: 0.76, blue: 0.86))    // soft pale lavender (loops)
    ]

    /// Returns true when the given moment is inside the "stars visible" window
    /// (roughly civil dusk → civil dawn) at the given time zone.
    static func isNight(at moment: Date, timeZone: TimeZone) -> Bool {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let h = Double(cal.component(.hour, from: moment)) +
                Double(cal.component(.minute, from: moment)) / 60.0
        return h < 5.5 || h > 20.5
    }

    static func interpolate(stops: [(Double, Color)], at x: Double) -> Color {
        guard let first = stops.first else { return .clear }
        if x <= first.0 { return first.1 }
        for i in 1..<stops.count {
            let (x0, c0) = stops[i - 1]
            let (x1, c1) = stops[i]
            if x <= x1 {
                let t = (x - x0) / max(0.0001, (x1 - x0))
                return mix(c0, c1, t: t)
            }
        }
        return stops.last!.1
    }

    static func mix(_ a: Color, _ b: Color, t: Double) -> Color {
        #if canImport(UIKit)
        let ua = UIColor(a), ub = UIColor(b)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        ua.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        ub.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let tt = CGFloat(t)
        return Color(
            red: Double(r1 + (r2 - r1) * tt),
            green: Double(g1 + (g2 - g1) * tt),
            blue: Double(b1 + (b2 - b1) * tt)
        )
        #else
        return t < 0.5 ? a : b
        #endif
    }
}

/// Continuous sky gradient behind the timeline strip + scattered stars on night portions.
/// Computes the destination-tz local hour at the top and bottom of the visible strip and
/// builds a single LinearGradient sampled densely between them, so the gradient flows
/// smoothly without the per-hour banding the old per-row tint produced.
private struct SkyGradientLayer: View {
    let day: PlanTimelineView.DayModel
    let hourStart: Int
    let hourCount: Int
    let height: CGFloat
    let width: CGFloat

    var body: some View {
        ZStack {
            // ONE continuous linear gradient flowing across the strip. No blur, no per-row
            // tints — the curated palette + LinearGradient's interpolation give a clean,
            // soothing wash. Opacity kept low so it never fights the pills or text.
            LinearGradient(
                stops: gradientStops,
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(0.55)

            // Stars: very subtle, only on deep-night portions, and only a few.
            Canvas { ctx, size in
                let rng = SeededRNG(seed: UInt64(hourStart) &* 7919 &+ UInt64(hourCount))
                for star in StarField.points(rng: rng, count: 28) {
                    let destHour = destinationHour(atNormalizedY: star.y)
                    let nightStrength = nightFactor(forHour: destHour)
                    if nightStrength < 0.4 { continue }
                    let pos = CGPoint(x: star.x * size.width, y: star.y * size.height)
                    let radius = star.size * 0.55
                    let alpha = nightStrength * star.brightness * 0.40
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: pos.x - radius, y: pos.y - radius,
                                                width: radius * 2, height: radius * 2)),
                        with: .color(.white.opacity(alpha))
                    )
                }
            }
            .allowsHitTesting(false)
        }
        .frame(width: width, height: height)
        .clipped()
        .allowsHitTesting(false)
    }

    /// Build LinearGradient stops by sampling DaylightTint colors for the destination TZ
    /// at fine-grained intervals across the strip's visible hour range.
    private var gradientStops: [Gradient.Stop] {
        let samples = max(8, hourCount * 4)  // 4 samples per hour for a smooth curve
        var out: [Gradient.Stop] = []
        for i in 0...samples {
            let t = Double(i) / Double(samples)               // 0..1 top→bottom
            let hourOffset = t * Double(hourCount)
            let moment = momentFor(hourOffset: hourOffset)
            let color = DaylightTint.color(at: moment, timeZone: day.destTZ)
            out.append(.init(color: color, location: t))
        }
        return out
    }

    private func momentFor(hourOffset: Double) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.displayTZ
        let base = cal.date(byAdding: Calendar.Component.hour, value: hourStart, to: day.date) ?? day.date
        return base.addingTimeInterval(hourOffset * 3600)
    }

    private func destinationHour(atNormalizedY y: Double) -> Double {
        let moment = momentFor(hourOffset: y * Double(hourCount))
        var cal = Calendar(identifier: .gregorian); cal.timeZone = day.destTZ
        return Double(cal.component(.hour, from: moment)) + Double(cal.component(.minute, from: moment)) / 60.0
    }

    /// 0..1 strength: 1 in deep night, 0 in full daylight, smooth in transition.
    private func nightFactor(forHour h: Double) -> Double {
        // Stars appear at civil dusk (~20:00), peak between 22–04, fade by civil dawn (~6:00).
        if h >= 5.5 && h <= 20.0 { return 0 }
        if h > 20.0 && h < 21.5 { return (h - 20.0) / 1.5 }
        if h > 21.5 || h < 4.0 { return 1.0 }
        if h >= 4.0 && h < 5.5 { return 1.0 - (h - 4.0) / 1.5 }
        return 0
    }
}

/// Tiny seeded PRNG so star placement is stable per strip but varies between strips.
private struct SeededRNG {
    var state: UInt64
    init(seed: UInt64) { self.state = seed == 0 ? 0xdeadbeef : seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 11) & 0x1FFFFFFFFFFFFF) / Double(1 << 53)
    }
}

private struct StarPoint {
    let x: Double          // 0..1
    let y: Double          // 0..1
    let size: CGFloat      // pixel radius
    let brightness: Double // 0..1
}

private enum StarField {
    static func points(rng: SeededRNG, count: Int) -> [StarPoint] {
        var rng = rng
        var out: [StarPoint] = []
        out.reserveCapacity(count)
        for _ in 0..<count {
            let x = rng.next()
            let y = rng.next()
            // Bias size: most stars tiny, a few brighter
            let r = rng.next()
            let size: CGFloat = r < 0.85 ? 0.7 : (r < 0.97 ? 1.2 : 1.8)
            let brightness = 0.45 + 0.55 * rng.next()
            out.append(StarPoint(x: x, y: y, size: size, brightness: brightness))
        }
        return out
    }
}

// MARK: - Action pill

private struct ActionPill: View {
    let pillModel: HourStripView.PillModel
    let onTap: () -> Void

    var body: some View {
        let styling = Tokens.styling(for: pillModel.action.kind)
        let isPoint = pillModel.action.kind == .melatonin || pillModel.height < 36

        Button(action: onTap) {
            if isPoint {
                ZStack {
                    Capsule()
                        .fill(styling.fill)
                        .frame(width: 36, height: 36)
                    ActionIcon(
                        kind: pillModel.action.kind,
                        size: 20,
                        strokeColor: styling.icon,
                        fillColor: .clear
                    )
                }
            } else {
                ZStack(alignment: .top) {
                    Capsule()
                        .fill(styling.fill)
                        .overlay(Capsule().stroke(styling.stroke, lineWidth: 1.5))
                        .frame(width: Tokens.pillLaneWidth, height: pillModel.height)
                    IconBadge(kind: pillModel.action.kind)
                        .padding(.top, 6)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct IconBadge: View {
    let kind: ActionKind
    var size: CGFloat = 30

    var body: some View {
        let styling = Tokens.styling(for: kind)
        ZStack {
            Circle()
                .fill(styling.fill)
                .overlay(Circle().stroke(styling.stroke, lineWidth: 1.2))
                .frame(width: size, height: size)
            ActionIcon(
                kind: kind,
                size: size * 0.65,
                strokeColor: styling.icon,
                fillColor: .clear
            )
        }
    }
}

// MARK: - Detail sheet

private struct ActionDetailSheet: View {
    let action: PlanActionModel
    let trip: TripModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Tokens.bgElev1.ignoresSafeArea()
            VStack(alignment: .leading, spacing: Tokens.s4) {
                HStack(spacing: Tokens.s3) {
                    IconBadge(kind: action.kind, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(action.kind.displayName)
                            .font(Tokens.title)
                            .foregroundStyle(Tokens.textPrimary)
                        Text(timeRange)
                            .font(Tokens.mono)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer()
                }

                Divider().background(Tokens.border)

                VStack(alignment: .leading, spacing: Tokens.s2) {
                    Text("WHY")
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.textTertiary)
                        .tracking(1.2)
                    Text(action.rationale)
                        .font(Tokens.body)
                        .foregroundStyle(Tokens.textPrimary)
                }

                VStack(alignment: .leading, spacing: Tokens.s2) {
                    Text("THE SCIENCE")
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.textTertiary)
                        .tracking(1.2)
                    Text(scienceText(for: action.kind))
                        .font(Tokens.body)
                        .foregroundStyle(Tokens.textSecondary)
                }

                Spacer()
            }
            .padding(Tokens.s5)
        }
    }

    private var timeRange: String {
        let f = DateFormatter()
        f.dateFormat = "EEE h:mma"
        f.timeZone = TimeZone(identifier: trip.originTZ) ?? .current
        if Int(action.endsAt.timeIntervalSince(action.startsAt)) < 60 {
            return f.string(from: action.startsAt)
        }
        return "\(f.string(from: action.startsAt)) → \(f.string(from: action.endsAt))"
    }

    private func scienceText(for kind: ActionKind) -> String {
        switch kind {
        case .seekLight:
            return "Bright light after your circadian low point (CBTmin, ~2.5h before wake time) advances your body clock — the strongest zeitgeber we have. Outdoor light is ~10,000 lux."
        case .avoidLight:
            return "Light before CBTmin delays your clock. To shift earlier (east), block evening and early-night light — sunglasses outside, dim screens."
        case .sleep:
            return "Sleeping during the target window gives the circadian system a stable dark period. You adapt ~3× faster than natural drift — if you sleep in the planned window."
        case .nap:
            return "A short in-flight nap (2–3h) during what will be nighttime at the destination helps pre-align your clock without disrupting your main sleep window."
        case .sleepIfPossible:
            return "This window is optional — sleep only if you're tired. Forcing sleep against your shifted schedule can backfire. A comfortable rest with eyes closed still helps."
        case .caffeineOK:
            return "Caffeine has a ~5–7h half-life. Strategic doses help you stay awake during the shifted schedule."
        case .caffeineAvoid:
            return "Avoiding caffeine 9+ hours before planned bedtime protects deep sleep, when circadian entrainment is strongest."
        case .melatonin:
            return "Low-dose (0.5 mg) fast-release melatonin ~5h before target bedtime signals 'dusk' to your clock. Higher doses cause grogginess without stronger phase-shift benefit."
        case .meal:
            return "Meal timing entrains your peripheral clocks (liver, gut) which lag behind the brain's master clock. Eating at destination meal times speeds whole-body adaptation."
        case .exercise:
            return "Aerobic exercise is a moderate zeitgeber. Morning exercise advances your clock (helps eastward); late-afternoon exercise delays it (helps westward)."
        }
    }
}

// MARK: - Why this plan sheet (transparency / trust)

private struct WhyThisPlanSheet: View {
    let trip: TripModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var devTapCount: Int = 0
    private var devUnlocked: Bool { devTapCount >= 5 }

    private var profile: UserProfileModel? {
        // Pull the first profile from the same context the trip lives in.
        let descriptor = FetchDescriptor<UserProfileModel>()
        return try? modelContext.fetch(descriptor).first
    }

    private var originTZ: TimeZone { TimeZone(identifier: trip.originTZ) ?? .current }
    private var destTZ: TimeZone { TimeZone(identifier: trip.destinationTZ) ?? .current }

    private var signedDelta: Double {
        CircadianMath.signedDelta(
            originTZ: originTZ, destinationTZ: destTZ,
            departureDate: trip.departureDate, arrivalDate: trip.arrivalDate
        )
    }

    private var direction: String {
        if abs(signedDelta) < 0.5 { return "none" }
        return signedDelta > 0 ? "east (phase advance)" : "west (phase delay)"
    }

    private var baseShift: Double {
        signedDelta > 0 ? Planner.shiftPerDayEastHours : Planner.shiftPerDayWestHours
    }

    private var chronotype: Chronotype { profile?.chronotype ?? .neutral }

    private var chronoMultiplier: Double {
        chronotype.shiftMultiplier(eastward: signedDelta > 0)
    }

    private var effectiveShift: Double { baseShift * chronoMultiplier }

    private var preTripDays: Int {
        guard abs(signedDelta) >= Planner.noAdaptThresholdHours else { return 0 }
        return min(Int(ceil(abs(signedDelta) / effectiveShift)), Planner.maxPreTripDays)
    }

    private var cbtMinHours: Double { chronotype.cbtMinHoursBeforeWake }

    private var melatoninDose: String {
        guard let p = profile, p.useMelatonin else { return "skipped (you opted out)" }
        if signedDelta > 0 { return "0.5 mg, 5 h before target bedtime (advance PRC peak)" }
        if signedDelta < 0 && abs(signedDelta) >= 4 { return "0.5 mg on awakening (delay direction)" }
        return "skipped (shift too small for westward melatonin to help)"
    }

    var body: some View {
        ZStack {
            Tokens.bgElev1.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.s5) {
                    header

                    // The PRC diagram with the user's planned light/sleep windows overlaid —
                    // single biggest trust builder. Lets you SEE that the algorithm puts your
                    // seek-light window in the delay zone and your sleep window in the avoid-light zone.
                    prcDiagramSection

                    // For long-haul flights, a mini timeline of the flight with CBTmin marked.
                    flightStripSection

                    if devUnlocked {
                        section("Your inputs") {
                            row("Origin", "\(trip.originIATA) — \(trip.originTZ)")
                            row("Destination", "\(trip.destinationIATA) — \(trip.destinationTZ)")
                            if let p = profile {
                                row("Habitual bedtime", minutesToHHMM(p.habitualBedtimeMinutes))
                                row("Habitual wake", minutesToHHMM(p.habitualWaketimeMinutes))
                                row("Chronotype", p.chronotype.displayName)
                                row("Caffeine", p.useCaffeine ? "yes" : "no")
                                row("Melatonin", p.useMelatonin ? "yes" : "no")
                            }
                            row("Departure", absDate(trip.departureDate, in: originTZ))
                            row("Arrival", absDate(trip.arrivalDate, in: destTZ))
                        }

                        section("The math") {
                            row("Signed time-zone delta",
                                String(format: "%+.1f h", signedDelta),
                                note: "Positive = east. Capped at ±12 h to pick the shorter direction.")
                            row("Direction", direction)
                            row("Base shift / day",
                                String(format: "%.2f h", baseShift),
                                note: "East = 1.00 h (intrinsic period ~24.2 h makes advances harder); west = 1.75 h.")
                            row("Chronotype multiplier",
                                String(format: "%.2f×", chronoMultiplier),
                                note: chronotypeNote)
                            row("Effective shift / day",
                                String(format: "%.2f h", effectiveShift))
                            row("Pre-trip days planned",
                                "\(preTripDays)",
                                note: "ceil(|delta| / effective shift), capped at \(Planner.maxPreTripDays).")
                            row("Estimated CBTmin",
                                String(format: "wake − %.1f h", cbtMinHours),
                                note: "Light after CBTmin → advance; before → delay. Source: Khalsa 2003; Burgess & Eastman 2005.")
                        }
                    }

                    section("What gets emitted each day") {
                        bullet("Sleep window — shifted by daily increment toward destination time.")
                        bullet("Seek-light window — 4 h on the side of CBTmin that drives your direction (Burgess 2011).")
                        bullet("Avoid-light window — 4 h on the opposite side of CBTmin.")
                        bullet("Anchor meal — ~45 min after wake; entrains peripheral (liver/gut) clocks.")
                        bullet("Exercise window — \(signedDelta > 0 ? "morning aerobic (advance)" : "late-afternoon aerobic (delay)").")
                        if let p = profile, p.useMelatonin {
                            bullet("Melatonin: \(melatoninDose).")
                        }
                        if let p = profile, p.useCaffeine {
                            bullet("Caffeine OK 1 h after wake until 9 h before bed; avoid after that.")
                        }
                    }

                    section("In-flight (if flight ≥ 4 h)") {
                        if signedDelta > 0 {
                            bullet("4 h BEFORE departure-tz CBTmin → SLEEP (eyemask, dark cabin). Sleep is the most reliable form of darkness in flight.")
                            bullet("4 h AFTER departure-tz CBTmin → SEEK LIGHT (window shade, cabin lights) to advance.")
                            bullet("Outside both windows → flexible rest.")
                        } else if signedDelta < 0 {
                            bullet("4 h BEFORE departure-tz CBTmin → SEEK LIGHT to delay your clock westward.")
                            bullet("4 h AFTER departure-tz CBTmin → SLEEP (eyemask, dark cabin). Light here would advance you (wrong direction).")
                            bullet("Outside both windows → flexible rest.")
                        } else {
                            bullet("No specific in-flight protocol — destination is in your time zone.")
                        }
                        bullet("Caffeine: avoid for the 4 h leading into any sleep window.")
                    }

                    section("What we don't model (yet)") {
                        bullet("Multi-leg / round-trip flights.")
                        bullet("Arrival activity constraints (e.g. \"meeting at 9 am day 1\").")
                        bullet("Personal sleep-debt or recent shift work.")
                        bullet("Age- and sex-specific PRC differences (research is still soft here).")
                    }

                    section("Sources") {
                        sourceLine("Burgess HJ (2011)",
                                   "Using Bright Light and Melatonin to Reduce Jet Lag — primary protocol; 4h windows, melatonin timing, daily shift caps.")
                        sourceLine("Roach & Sargent (2019)",
                                   "Interventions to Minimize Jet Lag After Westward and Eastward Flight — confirms departure-tz CBTmin anchor for in-flight.")
                        sourceLine("Eastman & Burgess (2009)",
                                   "How to Travel the World Without Jet Lag — protocol synthesis.")
                        sourceLine("Revell & Eastman (2005)",
                                   "How to trick mother nature... — evidence base for the ±4h light windows.")
                        sourceLine("Khalsa et al. (2003)",
                                   "A phase response curve to single bright light pulses — PRC shape.")
                        sourceLine("Lockley (Timeshifter)",
                                   "\"Sleep equals dark for the circadian clock\" — sleeping in a seek-light window worsens jet lag.")
                    }

                    // Tiny footer — version text doubles as the dev-section unlock
                    // (tap 5× to reveal the "Your inputs" + "The math" debug sections).
                    HStack(spacing: 6) {
                        Text("Version \(appVersionString)")
                            .font(Tokens.caption)
                            .foregroundStyle(Tokens.textTertiary)
                        if devUnlocked {
                            Text("· dev")
                                .font(Tokens.caption)
                                .foregroundStyle(Tokens.accent)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, Tokens.s4)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        devTapCount += 1
                    }

                    Spacer(minLength: Tokens.s8)
                }
                .padding(Tokens.s5)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Ph.x.bold.resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(Tokens.textSecondary)
                    .padding(10)
                    .background(Circle().fill(Tokens.bgBase))
            }
            .padding(Tokens.s4)
        }
    }

    private var chronotypeNote: String {
        switch (chronotype, signedDelta > 0) {
        case (.earlyBird, true): return "Larks advance ~15% faster than neutral."
        case (.earlyBird, false): return "Larks delay ~15% slower than neutral."
        case (.nightOwl, true): return "Owls advance ~15% slower than neutral."
        case (.nightOwl, false): return "Owls delay ~15% faster than neutral."
        case (.neutral, _): return "No multiplier applied."
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.s2) {
            Text("WHY THIS PLAN")
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.accent)
                .tracking(1.4)
            Text("Every input, every number, every decision the algorithm made.")
                .font(Tokens.title)
                .foregroundStyle(Tokens.textPrimary)
            Text("Built on the same peer-reviewed circadian research Timeshifter cites — open about every assumption so you can sanity-check us.")
                .font(Tokens.body)
                .foregroundStyle(Tokens.textSecondary)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            Text(title.uppercased())
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textTertiary)
                .tracking(1.2)
            VStack(alignment: .leading, spacing: Tokens.s2) {
                content()
            }
            .padding(Tokens.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusLarge, style: .continuous)
                    .fill(Tokens.bgBase)
            )
        }
    }

    private func row(_ label: String, _ value: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(Tokens.body)
                    .foregroundStyle(Tokens.textSecondary)
                Spacer()
                Text(value)
                    .font(Tokens.bodyMedium)
                    .foregroundStyle(Tokens.textPrimary)
                    .multilineTextAlignment(.trailing)
            }
            if let note {
                Text(note)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
            }
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Tokens.accent.opacity(0.6))
                .frame(width: 5, height: 5)
                .padding(.top, 8)
            Text(text)
                .font(Tokens.body)
                .foregroundStyle(Tokens.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sourceLine(_ citation: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(citation)
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textPrimary)
            Text(title)
                .font(Tokens.caption)
                .foregroundStyle(Tokens.textTertiary)
        }
    }

    private func minutesToHHMM(_ m: Int) -> String {
        String(format: "%02d:%02d", m / 60, m % 60)
    }

    private func absDate(_ d: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.dateFormat = "EEE d MMM, HH:mm zzz"
        return f.string(from: d)
    }

    // MARK: - Visual sections

    private var prcDiagramSection: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            Text("YOUR PLAN, ON THE PHASE-RESPONSE CURVE")
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textTertiary)
                .tracking(1.2)
            VStack(alignment: .leading, spacing: Tokens.s3) {
                PRCDiagramView(direction: signedDelta == 0 ? 0 : (signedDelta > 0 ? 1 : -1))
                    .frame(height: 150)
                Text("Light in the 4 hours \(signedDelta >= 0 ? "after" : "before") your CBTmin (~3 h before wake) is the strongest \(signedDelta >= 0 ? "advance" : "delay") cue. The opposite 4-hour window is when sleep — i.e. darkness — protects the shift.")
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Tokens.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusLarge, style: .continuous)
                    .fill(Tokens.bgBase)
            )
        }
    }

    @ViewBuilder
    private var flightStripSection: some View {
        let flightDur = trip.arrivalDate.timeIntervalSince(trip.departureDate)
        if flightDur >= 4 * 3600, signedDelta != 0 {
            VStack(alignment: .leading, spacing: Tokens.s3) {
                Text("YOUR FLIGHT, MAPPED TO CBTmin")
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.textTertiary)
                    .tracking(1.2)
                VStack(alignment: .leading, spacing: Tokens.s3) {
                    FlightStripView(trip: trip, originTZ: originTZ,
                                     cbtMinHoursBeforeWake: cbtMinHours,
                                     habitualWakeMinutes: profile?.habitualWaketimeMinutes ?? (7 * 60),
                                     direction: signedDelta > 0 ? 1 : -1)
                        .frame(height: 86)
                    Text("Departure-tz CBTmin marks the pivot. Per Burgess (2011) the algorithm puts \(signedDelta > 0 ? "sleep BEFORE and seek-light AFTER" : "seek-light BEFORE and sleep AFTER") it. Sleep is how you execute \"avoid light\" in flight.")
                        .font(Tokens.caption)
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Tokens.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.radiusLarge, style: .continuous)
                        .fill(Tokens.bgBase)
                )
            }
        } else {
            EmptyView()
        }
    }

    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }
}

// MARK: - PRC Diagram (small, owned visualization)

/// Stylized phase-response curve. X axis = hours relative to CBTmin (-12 to +12).
/// Y axis = direction of phase shift (delay below center, advance above).
/// Two colored bands mark the 4h windows on either side of CBTmin (Burgess 2011).
private struct PRCDiagramView: View {
    /// +1 east, -1 west, 0 none. Drives which band is the "active" highlight.
    let direction: Int

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let centerY = h * 0.55
            let amp: CGFloat = h * 0.30

            // Background bands: highlight the active 4h window per direction
            let leftBandX = w * (1.0 / 6.0) - w * (4.0/24.0) / 2.0
            let leftBandW = w * (4.0/24.0)
            let rightBandX = w * (5.0/6.0) - w * (4.0/24.0) / 2.0
            // 12h to either side of CBTmin spans the half-width; 4h = (4/12)*halfWidth = (4/24)*w each.
            // CBTmin is at the center: x = w/2.
            let cbtX = w / 2
            let oneHourW = w / 24.0
            let preBand = CGRect(x: cbtX - 4 * oneHourW, y: 0, width: 4 * oneHourW, height: h)
            let postBand = CGRect(x: cbtX, y: 0, width: 4 * oneHourW, height: h)
            _ = leftBandX; _ = leftBandW; _ = rightBandX  // (kept for clarity if revisited)

            // Sleep band color (cool indigo) and seek-light band color (warm orange).
            let advanceColor = Color(red: 0.95, green: 0.62, blue: 0.32)  // warm
            let delayColor   = Color(red: 0.20, green: 0.30, blue: 0.55)  // cool indigo

            // For east (advance): pre-CBTmin = sleep (cool), post-CBTmin = seek-light (warm).
            // For west (delay):   pre-CBTmin = seek-light (warm), post-CBTmin = sleep (cool).
            let preColor: Color  = direction >= 0 ? delayColor : advanceColor
            let postColor: Color = direction >= 0 ? advanceColor : delayColor
            let preActive  = direction != 0
            let postActive = direction != 0

            ctx.fill(Path(preBand),  with: .color(preColor.opacity(preActive ? 0.22 : 0.10)))
            ctx.fill(Path(postBand), with: .color(postColor.opacity(postActive ? 0.22 : 0.10)))

            // Axis line
            var axis = Path()
            axis.move(to: CGPoint(x: 0, y: centerY))
            axis.addLine(to: CGPoint(x: w, y: centerY))
            ctx.stroke(axis, with: .color(.gray.opacity(0.28)), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))

            // CBTmin tick
            var cbt = Path()
            cbt.move(to: CGPoint(x: cbtX, y: centerY - amp - 8))
            cbt.addLine(to: CGPoint(x: cbtX, y: centerY + amp + 8))
            ctx.stroke(cbt, with: .color(.gray.opacity(0.5)), style: StrokeStyle(lineWidth: 1.0))

            // PRC curve approximation: sine that swings from delay (negative, BEFORE CBTmin)
            // through zero AT CBTmin, into advance (positive, AFTER CBTmin), with steep slopes
            // in the 3–6h windows on either side. We use a damped sine for visual fidelity.
            var curve = Path()
            let samples = 200
            for i in 0...samples {
                let t = Double(i) / Double(samples)             // 0..1
                let hours = (t - 0.5) * 24.0                    // -12..+12
                // Damped sinusoid: value > 0 means advance, < 0 means delay.
                let envelope = exp(-pow(hours / 6.0, 2))         // peaks near ±0, falls off
                let raw = sin(.pi * hours / 12.0) * envelope     // negative pre-CBTmin, positive post
                let y = centerY - amp * CGFloat(raw)
                let x = CGFloat(t) * w
                if i == 0 { curve.move(to: CGPoint(x: x, y: y)) }
                else      { curve.addLine(to: CGPoint(x: x, y: y)) }
            }
            ctx.stroke(curve, with: .color(.primary.opacity(0.85)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

            // Labels
            ctx.draw(Text("delay")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.gray),
                     at: CGPoint(x: 22, y: centerY + amp - 4))
            ctx.draw(Text("advance")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.gray),
                     at: CGPoint(x: w - 28, y: centerY - amp + 4))
            ctx.draw(Text("CBTmin")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary.opacity(0.65)),
                     at: CGPoint(x: cbtX, y: centerY + amp + 16))
        }
        .accessibilityLabel("Phase response curve diagram")
    }
}

// MARK: - Flight strip mini-timeline

/// Horizontal mini-timeline of a single flight, with departure-tz CBTmin marked
/// and the seek-light/sleep windows colored per direction (Burgess 2011).
private struct FlightStripView: View {
    let trip: TripModel
    let originTZ: TimeZone
    let cbtMinHoursBeforeWake: Double
    let habitualWakeMinutes: Int
    /// +1 east, -1 west.
    let direction: Int

    private var depCBTmin: Date {
        // Pick the wake instance (today / +1 / +2) closest to flight midpoint.
        var cal = Calendar(identifier: .gregorian); cal.timeZone = originTZ
        let depDayStart = cal.startOfDay(for: trip.departureDate)
        let candidates: [Date] = (0...2).compactMap { (offset: Int) -> Date? in
            guard let day = cal.date(byAdding: Calendar.Component.day, value: offset, to: depDayStart) else { return nil }
            let wake = CircadianMath.dateAtMinutes(habitualWakeMinutes, onDay: day, timeZone: originTZ)
            return wake.addingTimeInterval(-cbtMinHoursBeforeWake * 3600)
        }
        let mid = trip.departureDate.addingTimeInterval(trip.arrivalDate.timeIntervalSince(trip.departureDate) / 2)
        return candidates.min { abs($0.timeIntervalSince(mid)) < abs($1.timeIntervalSince(mid)) }
            ?? mid
    }

    private func xPos(_ d: Date, width: CGFloat) -> CGFloat {
        let flightDur = trip.arrivalDate.timeIntervalSince(trip.departureDate)
        guard flightDur > 0 else { return 0 }
        let t = d.timeIntervalSince(trip.departureDate) / flightDur
        return CGFloat(min(max(t, 0), 1)) * width
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cbtX = xPos(depCBTmin, width: w)
            let preStart = xPos(depCBTmin.addingTimeInterval(-4 * 3600), width: w)
            let postEnd  = xPos(depCBTmin.addingTimeInterval(4 * 3600), width: w)

            let advanceColor = Color(red: 0.95, green: 0.62, blue: 0.32)
            let delayColor   = Color(red: 0.20, green: 0.30, blue: 0.55)
            let preColor: Color  = direction >= 0 ? delayColor : advanceColor
            let postColor: Color = direction >= 0 ? advanceColor : delayColor

            ZStack(alignment: .topLeading) {
                // Track
                Capsule()
                    .fill(Color.secondary.opacity(0.14))
                    .frame(width: w, height: 24)
                    .position(x: w/2, y: h/2)

                // Pre-CBTmin window
                if preStart < cbtX {
                    Capsule()
                        .fill(preColor.opacity(0.85))
                        .frame(width: max(0, cbtX - max(preStart, 0)), height: 22)
                        .position(x: (max(preStart, 0) + cbtX) / 2, y: h/2)
                }
                // Post-CBTmin window
                if postEnd > cbtX {
                    Capsule()
                        .fill(postColor.opacity(0.85))
                        .frame(width: max(0, min(postEnd, w) - cbtX), height: 22)
                        .position(x: (cbtX + min(postEnd, w)) / 2, y: h/2)
                }

                // CBTmin tick
                Rectangle()
                    .fill(Color.primary.opacity(0.7))
                    .frame(width: 1.2, height: 36)
                    .position(x: cbtX, y: h/2)
                Text("CBTmin")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(Tokens.textPrimary.opacity(0.7))
                    .position(x: max(28, min(w - 28, cbtX)), y: h/2 + 28)

                // Departure / arrival labels
                Text("✈ \(timeStr(trip.departureDate))")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(Tokens.textTertiary)
                    .position(x: 28, y: h/2 - 22)
                Text("\(timeStr(trip.arrivalDate)) ✈")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(Tokens.textTertiary)
                    .position(x: w - 28, y: h/2 - 22)
            }
        }
        .accessibilityLabel("Flight strip with CBTmin and PRC windows")
    }

    private func timeStr(_ d: Date) -> String {
        let f = DateFormatter(); f.timeZone = originTZ; f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
}

// MARK: - Flight details sheet

private struct FlightDetailsSheet: View {
    let trip: TripModel
    @Environment(\.dismiss) private var dismiss

    private var originTZ: TimeZone { TimeZone(identifier: trip.originTZ) ?? .current }
    private var destTZ: TimeZone { TimeZone(identifier: trip.destinationTZ) ?? .current }

    private var flightDuration: String {
        let secs = Int(trip.arrivalDate.timeIntervalSince(trip.departureDate))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    var body: some View {
        ZStack {
            Tokens.bgElev1.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.s5) {
                    HStack(spacing: Tokens.s3) {
                        ZStack {
                            Circle().fill(Color(red: 0.82, green: 0.88, blue: 0.96))
                                .frame(width: 56, height: 56)
                            Ph.airplane.fill.resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 28, height: 28)
                                .rotationEffect(.degrees(-30))
                                .foregroundStyle(Color(red: 0.35, green: 0.50, blue: 0.78))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(trip.flightCode ?? "Flight")
                                .font(Tokens.title)
                                .foregroundStyle(Tokens.textPrimary)
                            if let airline = trip.airlineName {
                                Text(airline)
                                    .font(Tokens.body)
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                        }
                        Spacer()
                    }
                    Divider().background(Tokens.border)

                    HStack(alignment: .top, spacing: Tokens.s4) {
                        cityBlock(iata: trip.originIATA, city: trip.originCity, time: trip.departureDate, tz: originTZ, label: "DEPARTURE")
                        Spacer(minLength: 0)
                        VStack(spacing: 4) {
                            Text(flightDuration)
                                .font(Tokens.captionStrong)
                                .foregroundStyle(Tokens.textSecondary)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Tokens.textTertiary)
                        }
                        .padding(.top, 14)
                        Spacer(minLength: 0)
                        cityBlock(iata: trip.destinationIATA, city: trip.destinationCity, time: trip.arrivalDate, tz: destTZ, label: "ARRIVAL")
                    }
                    .padding(Tokens.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.radiusLarge, style: .continuous)
                            .fill(Tokens.bgBase)
                    )
                    Spacer(minLength: Tokens.s8)
                }
                .padding(Tokens.s5)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Ph.x.bold.resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(Tokens.textSecondary)
                    .padding(10)
                    .background(Circle().fill(Tokens.bgBase))
            }
            .padding(Tokens.s4)
        }
    }

    private func cityBlock(iata: String, city: String, time: Date, tz: TimeZone, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textTertiary)
                .tracking(1.0)
            Text(iata)
                .font(Tokens.displaySerif)
                .foregroundStyle(Tokens.textPrimary)
            Text(city)
                .font(Tokens.body)
                .foregroundStyle(Tokens.textSecondary)
            Text(timeStr(time, in: tz))
                .font(Tokens.mono)
                .foregroundStyle(Tokens.textPrimary)
        }
    }

    private func timeStr(_ d: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.dateFormat = "EEE d MMM, HH:mm"
        return f.string(from: d)
    }
}

