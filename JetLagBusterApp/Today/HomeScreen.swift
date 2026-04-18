import SwiftUI
import SwiftData
import JetLagCore

// Small dotted arc between IATA codes
struct DottedFlightPathInline: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height * 0.75))
        p.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.75),
            control: CGPoint(x: rect.width * 0.5, y: -rect.height * 0.1)
        )
        return p
    }
}

struct HomeScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<TripModel> { $0.isActive == true })
    private var activeTrips: [TripModel]
    @Query private var profiles: [UserProfileModel]

    @State private var showTripSetup = false
    @State private var showSettings = false
    @State private var showPlan = false
    @State private var now = Date()

    private var launchRoute: String? {
        for (i, arg) in ProcessInfo.processInfo.arguments.enumerated() where arg == "--route" {
            return ProcessInfo.processInfo.arguments[safe: i + 1]
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Tokens.bgBase.ignoresSafeArea()
                content
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: {
                        BrandLogo(size: 28)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let trip = activeTrips.first {
                        Menu {
                            Button {
                                showPlan = true
                            } label: {
                                Label("Full plan", systemImage: "calendar.day.timeline.left")
                            }
                            Button {
                                regeneratePlan(trip)
                            } label: {
                                Label("Regenerate plan", systemImage: "arrow.triangle.2.circlepath")
                            }
                            Button {
                                showSettings = true
                            } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                            Divider()
                            Button(role: .destructive) {
                                endTrip(trip)
                            } label: {
                                Label("End trip", systemImage: "trash")
                            }
                        } label: {
                            AppIcon.menu(size: 24)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    } else {
                        Button { showSettings = true } label: {
                            AppIcon.menu(size: 24)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                }
            }
            .toolbarBackground(Tokens.bgBase, for: .navigationBar)
            .sheet(isPresented: $showTripSetup) {
                TripSetupWizard()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .navigationDestination(isPresented: $showPlan) {
                if let trip = activeTrips.first {
                    PlanTimelineView(trip: trip)
                }
            }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { now = $0 }
        .task {
            switch launchRoute {
            case "plan": showPlan = true
            case "settings": showSettings = true
            case "trip": showTripSetup = true
            default: break
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let trip = activeTrips.first {
            ActiveTripView(trip: trip, now: now, onFullPlan: { showPlan = true }, onEnd: { endTrip(trip) })
        } else {
            EmptyStateView(onCreate: { showTripSetup = true })
        }
    }

    private func endTrip(_ trip: TripModel) {
        NotificationScheduler.shared.clear(trip: trip)
        modelContext.delete(trip)
        try? modelContext.save()
    }

    private func regeneratePlan(_ trip: TripModel) {
        guard let profile = profiles.first else { return }
        // Clear existing notifications + actions
        NotificationScheduler.shared.clear(trip: trip)
        for action in trip.actions {
            modelContext.delete(action)
        }
        trip.actions = []

        // Regenerate
        let plan = JetLagCore.Planner.generate(trip: trip.toInput(), profile: profile.toInput())
        for action in plan.actions {
            let model = PlanActionModel(from: action)
            model.trip = trip
            modelContext.insert(model)
        }
        try? modelContext.save()
        Task { @MainActor in
            NotificationScheduler.shared.schedule(trip: trip)
        }
    }
}

// MARK: - Empty state

private struct EmptyStateView: View {
    let onCreate: () -> Void

    var body: some View {
        VStack(spacing: Tokens.s5) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Tokens.accentSoft)
                    .frame(width: 160, height: 160)
                    .blur(radius: 40)
                AirplaneIllustration()
                    .fill(Tokens.accent)
                    .frame(width: 96, height: 96)
                    .rotationEffect(.degrees(-18))
            }
            VStack(spacing: Tokens.s2) {
                Text("No trip yet")
                    .font(Tokens.title)
                    .foregroundStyle(Tokens.textPrimary)
                Text("Plan a flight to get a day-by-day\ncircadian schedule.")
                    .font(Tokens.body)
                    .foregroundStyle(Tokens.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            Button {
                onCreate()
            } label: {
                Label("Plan a trip", systemImage: "plus")
            }
            .buttonStyle(GlassPrimaryButtonStyle())
            .padding(.horizontal, Tokens.s5)
            .padding(.bottom, Tokens.s4)
        }
    }
}

// MARK: - Active trip

private struct ActiveTripView: View {
    let trip: TripModel
    let now: Date
    let onFullPlan: () -> Void
    let onEnd: () -> Void

    private var currentAction: PlanActionModel? {
        trip.actions
            .filter { $0.startsAt <= now && now <= $0.endsAt }
            .sorted { $0.endsAt < $1.endsAt }
            .first
    }

    private var upcomingActions: [PlanActionModel] {
        trip.actions
            .filter { $0.startsAt > now }
            .sorted { $0.startsAt < $1.startsAt }
            .prefix(3)
            .map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.s4) {
                routeHeader
                heroCard
                upcomingSection
            }
            .padding(.horizontal, Tokens.s4)
            .padding(.top, Tokens.s2)
            .padding(.bottom, Tokens.s8)
        }
    }

    private var routeHeader: some View {
        HStack(alignment: .center, spacing: Tokens.s3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(trip.originIATA)
                    .font(Tokens.title)
                    .foregroundStyle(Tokens.textPrimary)
                Text(trip.originCity)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
                    .lineLimit(1)
            }
            DottedFlightPathInline()
                .stroke(Tokens.textTertiary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 4]))
                .frame(width: 60, height: 24)
                .overlay(
                    AirplaneIllustration()
                        .fill(Tokens.textSecondary)
                        .frame(width: 24, height: 24)
                )
            VStack(alignment: .trailing, spacing: 0) {
                Text(trip.destinationIATA)
                    .font(Tokens.title)
                    .foregroundStyle(Tokens.textPrimary)
                Text(trip.destinationCity)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
                    .lineLimit(1)
            }
            Spacer()
            if let code = trip.flightCode {
                Text(code)
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.accent)
                    .padding(.horizontal, Tokens.s2)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Tokens.accentSoft))
            }
        }
    }

    private var heroCard: some View {
        Button(action: onFullPlan) {
            VStack(alignment: .leading, spacing: Tokens.s3) {
                if let action = currentAction {
                    CurrentActionHero(action: action, now: now)
                } else if let next = upcomingActions.first {
                    UpcomingHero(action: next, now: now)
                } else {
                    Text("All set")
                        .font(Tokens.title)
                        .foregroundStyle(Tokens.textPrimary)
                }
            }
            .padding(Tokens.s5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .heroBackground()
        }
        .buttonStyle(.plain)
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            HStack {
                Text("UP NEXT")
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.textTertiary)
                    .tracking(1.2)
                Spacer()
                Button { onFullPlan() } label: {
                    HStack(spacing: 4) {
                        Text("Full plan")
                        AppIcon.chevronRight(size: 10)
                    }
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.accent)
                }
            }
            VStack(spacing: Tokens.s2) {
                ForEach(upcomingActions) { action in
                    UpcomingRow(action: action, now: now)
                }
            }
        }
    }

}

// MARK: - Hero contents

private struct CurrentActionHero: View {
    let action: PlanActionModel
    let now: Date

    private var progress: Double {
        let total = action.endsAt.timeIntervalSince(action.startsAt)
        guard total > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(action.startsAt)
        return max(0, min(1, elapsed / total))
    }

    private var remaining: String {
        let s = Int(max(0, action.endsAt.timeIntervalSince(now)))
        let h = s / 3600
        let m = (s % 3600) / 60
        if h > 0 { return "\(h)h \(m)m left" }
        return "\(m)m left"
    }

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.s4) {
            VStack(alignment: .leading, spacing: Tokens.s2) {
                Text("NOW")
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.accent)
                    .tracking(1.4)
                Text(action.kind.displayName)
                    .font(Tokens.title)
                    .foregroundStyle(Tokens.textPrimary)
                Text(remaining)
                    .font(Tokens.headline)
                    .foregroundStyle(Tokens.textSecondary)
                Text(action.rationale)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
                    .padding(.top, Tokens.s2)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
            ProgressRing(progress: 1 - progress, kind: action.kind)
        }
    }
}

private struct UpcomingHero: View {
    let action: PlanActionModel
    let now: Date

    private var inWhen: String {
        let s = Int(max(0, action.startsAt.timeIntervalSince(now)))
        let h = s / 3600
        let m = (s % 3600) / 60
        if h >= 24 { return "in \(h / 24)d \(h % 24)h" }
        if h > 0 { return "in \(h)h \(m)m" }
        return "in \(m)m"
    }

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.s4) {
            VStack(alignment: .leading, spacing: Tokens.s2) {
                Text("NEXT")
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.textSecondary)
                    .tracking(1.4)
                Text(action.kind.displayName)
                    .font(Tokens.title)
                    .foregroundStyle(Tokens.textPrimary)
                Text(inWhen)
                    .font(Tokens.headline)
                    .foregroundStyle(Tokens.textSecondary)
                Text(action.rationale)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
                    .padding(.top, Tokens.s2)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
            IconBadge(kind: action.kind, size: 80)
        }
    }
}

private struct ProgressRing: View {
    let progress: Double
    let kind: ActionKind

    var body: some View {
        let styling = Tokens.styling(for: kind)
        ZStack {
            Circle()
                .stroke(Tokens.border, lineWidth: 6)
                .frame(width: 80, height: 80)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(styling.stroke, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .frame(width: 80, height: 80)
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: progress)
            ActionIcon(
                kind: kind,
                size: 34,
                strokeColor: styling.stroke,
                fillColor: .clear
            )
        }
    }
}

private struct UpcomingRow: View {
    let action: PlanActionModel
    let now: Date

    var body: some View {
        HStack(spacing: Tokens.s3) {
            IconBadge(kind: action.kind, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.kind.displayName)
                    .font(Tokens.bodyMedium)
                    .foregroundStyle(Tokens.textPrimary)
                Text(subtitle)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
            }
            Spacer()
            Text(timeString)
                .font(Tokens.mono)
                .foregroundStyle(Tokens.textSecondary)
        }
        .padding(Tokens.s3)
        .cardBackground(corner: Tokens.radiusMedium)
    }

    private var subtitle: String {
        let s = Int(max(0, action.startsAt.timeIntervalSince(now)))
        let h = s / 3600
        let m = (s % 3600) / 60
        if h >= 24 { return "in \(h / 24) day\(h / 24 == 1 ? "" : "s")" }
        if h > 0 { return "in \(h)h \(m)m" }
        return "in \(m)m"
    }

    private var timeString: String {
        let f = DateFormatter()
        f.dateFormat = "EEE h:mma"
        return f.string(from: action.startsAt).lowercased()
    }
}
