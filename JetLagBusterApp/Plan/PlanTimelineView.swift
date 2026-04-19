import SwiftUI
import SwiftData
import JetLagCore
import PhosphorSwift

struct PlanTimelineView: View {
    let trip: TripModel
    @State private var selected: PlanActionModel?
    @State private var now = Date()
    @State private var showWhy = false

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
                    Ph.info.bold.resizable()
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
            LazyVStack(spacing: 0, pinnedViews: []) {
                ForEach(dayModelsWithActions, id: \.0.date) { day, actions in
                    DayBandRow(day: day, trip: trip)
                        .id(day.date)
                    HourStripView(
                        day: day,
                        trip: trip,
                        actions: actions,
                        now: now,
                        onTap: { selected = $0 }
                    )
                }
            }
            .padding(.bottom, Tokens.s12)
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

        return map.values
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
        VStack(spacing: 6) {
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
            HStack {
                Text(trip.originIATA)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Tokens.textTertiary)
                    .tracking(1.0)
                Spacer()
                Text("home time  ·  destination time")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Tokens.textTertiary.opacity(0.7))
                Spacer()
                Text(trip.destinationIATA)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Tokens.accent)
                    .tracking(1.0)
            }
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

    private let sideColumnWidth: CGFloat = 54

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
            // Reserve a dedicated side lane on the right for the flight pill when this day contains the flight.
            let flightLaneWidth: CGFloat = flightSpansThisDay ? (Tokens.pillLaneWidth + 8) : 0
            let effectiveSideWidth = sideColumnWidth
            let timelineWidth = geo.size.width - (effectiveSideWidth * 2) - flightLaneWidth
            let centerX = effectiveSideWidth + timelineWidth / 2

            ZStack(alignment: .topLeading) {
                HourGrid(
                    sideWidth: effectiveSideWidth,
                    day: day,
                    hourStart: hourRange.start,
                    hourCount: visibleHourCount,
                    originTZ: TimeZone(identifier: trip.originTZ) ?? .current
                )

                // Flight pill on its own right-side lane (outside the action pill zone)
                if flightSpansThisDay {
                    FlightPill(
                        startY: y(for: flightStart),
                        endY: y(for: flightEnd),
                        showTakeoff: trip.departureDate >= dayStart,
                        showLanding: trip.arrivalDate <= dayEnd,
                        flightLabel: flightPillLabel
                    )
                    .frame(width: Tokens.pillLaneWidth)
                    .position(
                        x: geo.size.width - effectiveSideWidth - (flightLaneWidth / 2),
                        y: (y(for: flightStart) + y(for: flightEnd)) / 2
                    )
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
                        .position(x: effectiveSideWidth, y: y)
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
        var placed: [(PlanActionModel, CGFloat)] = []
        var left: [(Date, Date)] = []
        var right: [(Date, Date)] = []

        for action in actions.sorted(by: { $0.startsAt < $1.startsAt }) {
            let span = (max(action.startsAt, dayStart), min(action.endsAt, dayEnd))
            let overlapsLeft = left.contains { !(span.1 <= $0.0 || span.0 >= $0.1) }
            let overlapsRight = right.contains { !(span.1 <= $0.0 || span.0 >= $0.1) }

            let offset: CGFloat
            if !overlapsLeft {
                offset = -(Tokens.pillLaneWidth/2 + 4)
                left.append(span)
            } else if !overlapsRight {
                offset = (Tokens.pillLaneWidth/2 + 4)
                right.append(span)
            } else {
                offset = (Tokens.pillLaneWidth/2 + 4)
                right.append(span)
            }
            placed.append((action, offset))
        }

        return placed.map { action, offset in
            PillModel(
                id: "\(action.id)-\(Int(dayStart.timeIntervalSince1970))",
                action: action,
                yStart: y(for: action.startsAt),
                yEnd: y(for: action.endsAt),
                xOffset: offset
            )
        }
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
                    Text(hourLabel(moment, timeZone: originTZ))
                        .font(Tokens.hourLabel)
                        .foregroundStyle(Tokens.textTertiary)
                        .frame(width: sideWidth, alignment: .leading)
                        .padding(.leading, Tokens.s4)
                    Rectangle().fill(Tokens.border).frame(height: 1)
                    Text(hourLabel(moment, timeZone: day.destTZ))
                        .font(Tokens.hourLabel)
                        .foregroundStyle(Tokens.textTertiary)
                        .frame(width: sideWidth, alignment: .trailing)
                        .padding(.trailing, Tokens.s4)
                }
                .frame(height: Tokens.hourHeight, alignment: .top)
                .background(DaylightTint.color(at: moment, timeZone: day.destTZ))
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

        // Smooth piecewise gradient across 24h. Subtle (alpha ~0.10) so it doesn't
        // overwhelm the action pills.
        // Anchor colors:
        //   00:00 deep navy — night
        //   05:30 indigo    — pre-dawn
        //   06:30 amber     — sunrise
        //   09:00 sky cyan  — morning
        //   13:00 pale blue — midday
        //   17:00 warm gold — afternoon
        //   19:00 magenta   — sunset
        //   21:00 violet    — dusk
        //   23:00 navy      — night
        let stops: [(Double, Color)] = [
            (0,    Color(red: 0.06, green: 0.07, blue: 0.18)),
            (5.5,  Color(red: 0.17, green: 0.18, blue: 0.36)),
            (6.5,  Color(red: 0.95, green: 0.62, blue: 0.32)),
            (9.0,  Color(red: 0.62, green: 0.82, blue: 0.95)),
            (13.0, Color(red: 0.74, green: 0.88, blue: 0.97)),
            (17.0, Color(red: 0.97, green: 0.78, blue: 0.46)),
            (19.0, Color(red: 0.92, green: 0.45, blue: 0.50)),
            (21.0, Color(red: 0.40, green: 0.28, blue: 0.55)),
            (23.0, Color(red: 0.10, green: 0.10, blue: 0.24)),
            (24.0, Color(red: 0.06, green: 0.07, blue: 0.18))
        ]
        return interpolate(stops: stops, at: h).opacity(0.10)
    }

    private static func interpolate(stops: [(Double, Color)], at x: Double) -> Color {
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

    private static func mix(_ a: Color, _ b: Color, t: Double) -> Color {
        // SwiftUI Color doesn't expose components directly across platforms.
        // Round-trip through UIColor for deterministic mixing on iOS.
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

                    section("What gets emitted each day") {
                        bullet("Sleep window — shifted by daily increment toward destination time.")
                        bullet("Seek-light window — 3 h, positioned relative to CBTmin per direction.")
                        bullet("Avoid-light window — 3 h, opposite side of CBTmin.")
                        bullet("Anchor meal — \(profile?.useMelatonin == true ? "" : "")~45 min after wake; entrains peripheral (liver/gut) clocks.")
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
                            bullet("Mid-flight nap window — eyemask, dim cabin (advances clock).")
                            bullet("Avoid caffeine 4 h before that nap.")
                        } else if signedDelta < 0 {
                            bullet("Stay awake mid-flight — open shade, cabin lights (delays clock).")
                            bullet("Caffeine OK during this window.")
                            bullet("Optional rest in late flight if tired.")
                        } else {
                            bullet("No specific in-flight protocol — destination is in your time zone.")
                        }
                    }

                    section("What we don't model (yet)") {
                        bullet("Multi-leg / round-trip flights.")
                        bullet("Arrival activity constraints (e.g. \"meeting at 9 am day 1\").")
                        bullet("Personal sleep-debt or recent shift work.")
                        bullet("Age- and sex-specific PRC differences (research is still soft here).")
                    }

                    section("Sources") {
                        sourceLine("Eastman & Burgess (2009)", "How to travel the world without jet lag")
                        sourceLine("Burgess (2010)", "Melatonin treatment to phase shift")
                        sourceLine("Khalsa et al. (2003)", "A phase response curve to single bright light pulses")
                        sourceLine("Czeisler (1999)", "Stability, precision, and near-24-hour period of the human circadian pacemaker")
                        sourceLine("Burke et al. (2015)", "Effects of caffeine on the human circadian clock in vivo and in vitro")
                        sourceLine("Wehrens et al. (2017)", "Meal timing regulates the human circadian system")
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
}
