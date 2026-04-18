import SwiftUI
import JetLagCore
import PhosphorSwift

struct PlanTimelineView: View {
    let trip: TripModel
    @State private var selected: PlanActionModel?
    @State private var now = Date()

    var body: some View {
        ZStack {
            Tokens.bgBase.ignoresSafeArea()
            if trip.actions.isEmpty {
                emptyPlanState
            } else {
                content
            }
        }
        .navigationTitle(trip.originCity)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Tokens.bgBase, for: .navigationBar)
        .sheet(item: $selected) { action in
            ActionDetailSheet(action: action, trip: trip)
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
            Text("Your destination is close enough to home that jet lag shouldn't hit you. Stay on your usual schedule.")
                .font(Tokens.body)
                .foregroundStyle(Tokens.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Tokens.s8)
        }
    }

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: []) {
                    CloudsHeader(originCity: trip.originCity, destCity: trip.destinationCity)
                        .padding(.bottom, Tokens.s2)

                    ForEach(dayModelsWithActions, id: \.0.date) { day, actions in
                        DayBandRow(day: day)
                            .id(day.date)
                        HourStripView(
                            day: day,
                            actions: actions,
                            now: now,
                            onTap: { selected = $0 }
                        )
                    }
                }
                .padding(.bottom, Tokens.s12)
            }
            .onAppear {
                let target = firstInterestingDay
                if let target {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        withAnimation { proxy.scrollTo(target.date, anchor: .top) }
                    }
                }
            }
        }
    }

    private var firstInterestingDay: DayModel? {
        // Prefer today if it has actions; otherwise first day with actions.
        if let today = dayModelsWithActions.first(where: { Calendar.current.isDateInToday($0.0.date) }) {
            return today.0
        }
        return dayModelsWithActions.first?.0
    }

    // MARK: - Day assembly

    struct DayModel: Hashable {
        let date: Date                  // local start-of-day in displayTZ
        let displayTZ: TimeZone         // origin TZ pre-arrival, destination TZ post
        let destTZ: TimeZone            // always the destination TZ
        let isPostArrival: Bool
    }

    /// Groups actions into their display day, skipping empty days.
    var dayModelsWithActions: [(DayModel, [PlanActionModel])] {
        let originTZ = TimeZone(identifier: trip.originTZ) ?? .current
        let destTZ = TimeZone(identifier: trip.destinationTZ) ?? .current
        var originCal = Calendar(identifier: .gregorian); originCal.timeZone = originTZ
        var destCal = Calendar(identifier: .gregorian); destCal.timeZone = destTZ

        struct Bucket { let model: DayModel; var actions: [PlanActionModel] }
        var map: [String: Bucket] = [:]

        for action in trip.actions {
            // Decide display TZ based on midpoint vs arrival.
            let mid = Date(timeIntervalSince1970: (action.startsAt.timeIntervalSince1970 + action.endsAt.timeIntervalSince1970) / 2)
            let isPost = mid >= trip.arrivalDate
            let tz = isPost ? destTZ : originTZ
            let cal = isPost ? destCal : originCal

            // Emit on every local day the action overlaps (so cross-midnight sleep appears on both).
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

        return map.values
            .map { ($0.model, $0.actions.sorted { $0.startsAt < $1.startsAt }) }
            .sorted { $0.0.date < $1.0.date }
    }
}

// MARK: - Clouds header

private struct CloudsHeader: View {
    let originCity: String
    let destCity: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Tokens.bgBase, Color(red: 0.88, green: 0.89, blue: 0.93)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 160)

            // Clouds
            HStack {
                Capsule()
                    .fill(.white)
                    .frame(width: 120, height: 24)
                    .offset(x: -16, y: -12)
                Spacer()
                Capsule()
                    .fill(.white)
                    .frame(width: 90, height: 20)
                    .offset(x: 0, y: 30)
            }
            .padding(.horizontal, Tokens.s4)

            // Dotted flight path
            FlightPath()
                .stroke(Tokens.textTertiary.opacity(0.5), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6]))
                .frame(height: 120)
                .padding(.horizontal, Tokens.s8)
        }
        .frame(height: 160)
    }
}

private struct FlightPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height * 0.7))
        p.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.25),
            control: CGPoint(x: rect.width * 0.5, y: rect.height * 0.0)
        )
        return p
    }
}

// MARK: - Day band (with diagonal hatching)

private struct DayBandRow: View {
    let day: PlanTimelineView.DayModel

    var body: some View {
        HStack {
            Text(dayLabel)
                .font(Tokens.label)
                .foregroundStyle(Tokens.textSecondary)
            Spacer()
            Text(destLabel)
                .font(Tokens.label)
                .foregroundStyle(Tokens.textTertiary)
        }
        .padding(.horizontal, Tokens.s4)
        .padding(.vertical, Tokens.s2)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                Tokens.bgBand
                HatchPattern()
                    .fill(Tokens.bgHatch)
                    .opacity(0.35)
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
        // Show the destination city + its current clock time at the local day start.
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "h a"
        timeFormatter.timeZone = day.destTZ
        return "\(destCityShort) \(timeFormatter.string(from: day.date))"
    }

    private var destCityShort: String { "" } // Filled by the parent if needed
}

private struct HatchPattern: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let spacing: CGFloat = 8
        var x: CGFloat = -rect.height
        while x < rect.width {
            p.move(to: CGPoint(x: x, y: rect.height))
            p.addLine(to: CGPoint(x: x + rect.height, y: 0))
            p.closeSubpath()
            p.move(to: CGPoint(x: x + 1, y: rect.height))
            p.addLine(to: CGPoint(x: x + 1 + rect.height, y: 0))
            x += spacing
        }
        return p.strokedPath(StrokeStyle(lineWidth: 1))
    }
}

// MARK: - Hour strip (single day vertical timeline)

private struct HourStripView: View {
    let day: PlanTimelineView.DayModel
    let actions: [PlanActionModel]
    let now: Date
    let onTap: (PlanActionModel) -> Void

    private let sideColumnWidth: CGFloat = 54

    // Visible hour range — show only hours with actions ±1 hour.
    private var hourRange: (start: Int, end: Int) {
        let dayStart = day.date
        if actions.isEmpty { return (8, 22) }

        let hourOf = { (d: Date) -> Int in
            Int((max(d, dayStart).timeIntervalSince(dayStart) / 3600).rounded(.down))
        }
        let starts = actions.map { hourOf($0.startsAt) }.min() ?? 0
        let ends = actions.map { hourOf($0.endsAt) + 1 }.max() ?? 24
        return (max(0, starts - 1), min(24, ends + 1))
    }

    private var visibleHourCount: Int { hourRange.end - hourRange.start }
    private var stripHeight: CGFloat { CGFloat(visibleHourCount) * Tokens.hourHeight }

    var body: some View {
        GeometryReader { geo in
            let timelineWidth = geo.size.width - (sideColumnWidth * 2)
            ZStack(alignment: .topLeading) {
                HourGrid(sideWidth: sideColumnWidth, day: day, hourStart: hourRange.start, hourCount: visibleHourCount)

                ForEach(actionsForDay) { pillModel in
                    ActionPill(pillModel: pillModel, onTap: { onTap(pillModel.action) })
                        .frame(width: Tokens.pillLaneWidth)
                        .position(
                            x: sideColumnWidth + timelineWidth/2 + pillModel.xOffset,
                            y: pillModel.yMid
                        )
                }

                if let y = nowLineY {
                    Rectangle()
                        .fill(Tokens.accent)
                        .frame(height: 1.5)
                        .frame(maxWidth: .infinity)
                        .position(x: geo.size.width / 2, y: y)
                    Circle()
                        .fill(Tokens.accent)
                        .frame(width: 8, height: 8)
                        .position(x: sideColumnWidth, y: y)
                }
            }
            .frame(height: stripHeight)
        }
        .frame(height: stripHeight)
    }

    // MARK: - Pill model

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
        let dayStart = day.date
        let dayEnd = dayStart.addingTimeInterval(24 * 3600)
        let visible = actions

        // Two lanes: left (-offset) and right (+offset). Assign to reduce overlap.
        var placed: [(PlanActionModel, CGFloat)] = []
        var left: [(Date, Date)] = []
        var right: [(Date, Date)] = []

        for action in visible.sorted(by: { $0.startsAt < $1.startsAt }) {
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
                // Both lanes occupied — stack in right lane anyway
                offset = (Tokens.pillLaneWidth/2 + 4)
                right.append(span)
            }
            placed.append((action, offset))
        }

        let hourStart = hourRange.start
        return placed.map { action, offset in
            let s = max(action.startsAt, dayStart)
            let e = min(action.endsAt, dayEnd)
            let sHour = s.timeIntervalSince(dayStart) / 3600
            let eHour = e.timeIntervalSince(dayStart) / 3600
            let yStart = CGFloat(sHour - Double(hourStart)) * Tokens.hourHeight
            let yEnd = CGFloat(eHour - Double(hourStart)) * Tokens.hourHeight
            return PillModel(
                id: "\(action.id)-\(dayStart.timeIntervalSince1970)",
                action: action,
                yStart: yStart,
                yEnd: yEnd,
                xOffset: offset
            )
        }
    }

    private var nowLineY: CGFloat? {
        let dayStart = day.date
        let dayEnd = dayStart.addingTimeInterval(24 * 3600)
        guard now >= dayStart && now < dayEnd else { return nil }
        let hour = now.timeIntervalSince(dayStart) / 3600
        let y = CGFloat(hour - Double(hourRange.start)) * Tokens.hourHeight
        guard y >= 0 && y <= stripHeight else { return nil }
        return y
    }
}

// MARK: - Hour grid

private struct HourGrid: View {
    let sideWidth: CGFloat
    let day: PlanTimelineView.DayModel
    let hourStart: Int
    let hourCount: Int

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<hourCount, id: \.self) { i in
                let hour = hourStart + i
                HStack(spacing: 0) {
                    Text(hourLabel(hour, timeZone: day.displayTZ))
                        .font(Tokens.hourLabel)
                        .foregroundStyle(Tokens.textTertiary)
                        .frame(width: sideWidth, alignment: .leading)
                        .padding(.leading, Tokens.s4)

                    Rectangle()
                        .fill(Tokens.border)
                        .frame(height: 1)

                    Text(hourLabel(hour, timeZone: day.destTZ))
                        .font(Tokens.hourLabel)
                        .foregroundStyle(Tokens.textTertiary)
                        .frame(width: sideWidth, alignment: .trailing)
                        .padding(.trailing, Tokens.s4)
                }
                .frame(height: Tokens.hourHeight, alignment: .top)
            }
        }
    }

    private func hourLabel(_ hour: Int, timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = day.displayTZ
        let d = cal.date(byAdding: .hour, value: hour, to: day.date) ?? day.date
        let f = DateFormatter()
        f.timeZone = timeZone
        f.dateFormat = "ha"
        return f.string(from: d).lowercased()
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
        let originTZ = TimeZone(identifier: trip.originTZ) ?? .current
        f.timeZone = originTZ
        if Int(action.endsAt.timeIntervalSince(action.startsAt)) < 60 {
            return f.string(from: action.startsAt)
        }
        return "\(f.string(from: action.startsAt)) → \(f.string(from: action.endsAt))"
    }

    private func scienceText(for kind: ActionKind) -> String {
        switch kind {
        case .seekLight:
            return "Bright light after your circadian low point (CBTmin, ~2.5h before your habitual wake time) advances your body clock — the strongest zeitgeber we have. Outdoor light is ~10,000 lux; even overcast daylight beats any indoor lighting."
        case .avoidLight:
            return "Light before CBTmin delays your clock. To shift earlier (east), block evening and early-night light — sunglasses outside, dim screens, warm-temperature bulbs."
        case .sleep:
            return "Sleeping during the target window gives the circadian system a stable dark period. Every day you adapt ~3x faster than natural drift — if you actually sleep in the planned window."
        case .caffeineOK:
            return "Caffeine has a ~5–7 hour half-life. Strategic doses help you stay awake during the shifted schedule without eating into your target sleep window."
        case .caffeineAvoid:
            return "Avoiding caffeine 9+ hours before planned bedtime protects deep sleep, which is when circadian entrainment is strongest."
        case .melatonin:
            return "Low-dose (0.5 mg) fast-release melatonin ~5h before target bedtime signals 'dusk' to your body clock. Higher doses cause grogginess without stronger phase-shift benefit."
        }
    }
}
