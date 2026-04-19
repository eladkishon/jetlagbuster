import SwiftUI
import SwiftData
import JetLagCore
import PhosphorSwift

struct HomeScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<TripModel> { $0.isActive == true })
    private var activeTrips: [TripModel]
    @Query private var profiles: [UserProfileModel]

    @State private var showTripSetup = false
    @State private var editingTrip: TripModel?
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
                    // Decorative logo — not a button
                    BrandLogo(size: 30)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .sharedBackgroundVisibility(.hidden)
                if !activeTrips.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showPlan = true } label: {
                            Ph.calendarBlank.bold.resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 22, height: 22)
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Ph.gear.bold.resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 22, height: 22)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }
            }
            .toolbarBackground(Tokens.bgBase, for: .navigationBar)
            .sheet(isPresented: $showTripSetup) {
                TripSetupWizard()
            }
            .sheet(item: $editingTrip) { trip in
                TripSetupWizard(editingTrip: trip)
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
            ActiveTripView(
                trip: trip,
                now: now,
                onFullPlan: { showPlan = true },
                onEdit: { editingTrip = trip },
                onEnd: { endTrip(trip) }
            )
        } else {
            EmptyStateView(onCreate: { showTripSetup = true })
        }
    }

    private func endTrip(_ trip: TripModel) {
        NotificationScheduler.shared.clear(trip: trip)
        modelContext.delete(trip)
        try? modelContext.save()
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
                Ph.airplaneInFlight.duotone
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 96, height: 96)
                    .foregroundStyle(Tokens.accent)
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
    let onEdit: () -> Void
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
                Button(action: onEdit) { routeHeader }
                    .buttonStyle(.plain)
                heroCard
                upcomingSection
                tripActions
            }
            .padding(.horizontal, Tokens.s4)
            .padding(.top, Tokens.s2)
            .padding(.bottom, Tokens.s8)
        }
    }

    private var tripActions: some View {
        HStack(spacing: Tokens.s3) {
            Button(action: onEdit) {
                HStack(spacing: 6) {
                    Ph.pencilSimple.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 14, height: 14)
                    Text("Edit trip")
                }
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.s3)
                .background(Capsule().fill(Tokens.bgElev1))
                .overlay(Capsule().stroke(Tokens.border, lineWidth: 1))
            }
            Button(action: onEnd) {
                HStack(spacing: 6) {
                    Ph.trash.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 14, height: 14)
                    Text("End trip")
                }
                .font(Tokens.captionStrong)
                .foregroundStyle(Tokens.danger)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.s3)
                .background(Capsule().fill(Tokens.danger.opacity(0.08)))
                .overlay(Capsule().stroke(Tokens.danger.opacity(0.3), lineWidth: 1))
            }
        }
        .padding(.top, Tokens.s3)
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
            Spacer(minLength: 0)
            Ph.arrowRight.bold.resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)
                .foregroundStyle(Tokens.textTertiary)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(trip.destinationIATA)
                    .font(Tokens.title)
                    .foregroundStyle(Tokens.textPrimary)
                Text(trip.destinationCity)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
                    .lineLimit(1)
            }
            if let code = trip.flightCode {
                Text(code)
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.accent)
                    .padding(.horizontal, Tokens.s2)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Tokens.accentSoft))
                    .padding(.leading, Tokens.s2)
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
                    Button { onFullPlan() } label: {
                        UpcomingRow(action: action, now: now)
                    }
                    .buttonStyle(.plain)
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
        NaturalTime.remaining(until: action.endsAt, from: now)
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
        NaturalTime.inWhen(at: action.startsAt, from: now)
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
            AppIcon.chevronRight(size: 12)
                .foregroundStyle(Tokens.textTertiary)
        }
        .padding(Tokens.s3)
        .cardBackground(corner: Tokens.radiusMedium)
    }

    private var subtitle: String {
        NaturalTime.inWhen(at: action.startsAt, from: now)
    }

    private var timeString: String {
        NaturalTime.clockOnly(action.startsAt)
    }
}

// MARK: - Natural language time

enum NaturalTime {
    /// "in 30 minutes", "in 2 hours", "in 5 hours", "tomorrow", "in 2 days", "Sunday"
    static func inWhen(at target: Date, from now: Date = Date()) -> String {
        let secs = Int(max(0, target.timeIntervalSince(now)))
        if secs < 60 { return "any moment" }
        let minutes = secs / 60
        if minutes < 60 { return "in \(minutes) min" }
        let hours = minutes / 60
        if hours == 1 { return "in about an hour" }
        if hours < 6 { return "in \(hours) hours" }

        let cal = Calendar.current
        if cal.isDateInTomorrow(target) {
            return "tomorrow · \(clockOnly(target))"
        }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: target)).day ?? 0
        if days == 0 { return "later today · \(clockOnly(target))" }
        if days < 7 {
            let f = DateFormatter(); f.dateFormat = "EEEE"
            return "\(f.string(from: target)) · \(clockOnly(target))"
        }
        let f = DateFormatter(); f.dateFormat = "MMM d"
        return f.string(from: target)
    }

    /// Remaining time from now: "2 hours left", "45 minutes left", "almost done"
    static func remaining(until target: Date, from now: Date = Date()) -> String {
        let secs = Int(max(0, target.timeIntervalSince(now)))
        if secs < 60 { return "almost done" }
        let minutes = secs / 60
        if minutes < 60 { return "\(minutes) min left" }
        let hours = Double(minutes) / 60.0
        if hours < 1.5 { return "about 1 hour left" }
        if minutes % 60 < 10 || minutes % 60 > 50 {
            let rounded = Int(hours.rounded())
            return "about \(rounded) hours left"
        }
        return "\(Int(hours)) hr \(minutes % 60) min left"
    }

    /// "9:30 pm"
    static func clockOnly(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        f.amSymbol = "am"; f.pmSymbol = "pm"
        return f.string(from: date)
    }
}
