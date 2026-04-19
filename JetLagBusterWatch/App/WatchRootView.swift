import SwiftUI
import SwiftData
import JetLagCore

struct WatchRootView: View {
    @Query(filter: #Predicate<TripModel> { $0.isActive == true })
    private var activeTrips: [TripModel]
    @State private var now = Date()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let trip = activeTrips.first {
                WatchTodayView(trip: trip, now: now)
            } else {
                WatchEmptyView()
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now = $0 }
    }
}

struct WatchTodayView: View {
    let trip: TripModel
    let now: Date

    private var currentAction: PlanActionModel? {
        trip.actions
            .filter { $0.startsAt <= now && now <= $0.endsAt }
            .sorted { $0.endsAt < $1.endsAt }
            .first
    }

    private var nextAction: PlanActionModel? {
        trip.actions
            .filter { $0.startsAt > now }
            .sorted { $0.startsAt < $1.startsAt }
            .first
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let action = currentAction {
                    currentCard(action)
                } else if let next = nextAction {
                    upcomingCard(next)
                } else {
                    Text("All set")
                        .font(.headline)
                        .foregroundStyle(.white)
                }

                if let next = nextAction, currentAction != nil {
                    nextChip(next)
                }

                tripLabel

                // Full upcoming-plan list — scrollable, every action you haven't completed yet.
                if !upcomingActions.isEmpty {
                    fullPlanSection
                }
            }
            .padding(.horizontal, 6)
        }
    }

    private var upcomingActions: [PlanActionModel] {
        // All future actions, plus the current one if any, sorted by start time.
        let cutoff = currentAction?.endsAt ?? now
        return trip.actions
            .filter { $0.startsAt > cutoff || ($0.startsAt <= now && now <= $0.endsAt) }
            .sorted { $0.startsAt < $1.startsAt }
    }

    private var fullPlanSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FULL PLAN")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(0.45))
                .tracking(1.0)
                .padding(.top, 6)
                .padding(.horizontal, 4)
            ForEach(upcomingActions, id: \.id) { action in
                planRow(action)
            }
        }
    }

    private func planRow(_ action: PlanActionModel) -> some View {
        // Horizontal capsule pill matching iPhone timeline aesthetic: filled with the
        // action-kind color, icon left, name + time right.
        let color = kindColor(action.kind)
        return HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.95))
                    .frame(width: 28, height: 28)
                Image(systemName: action.kind.sfSymbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(action.kind.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(timeLabel(for: action))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(
            Capsule()
                .fill(color.opacity(0.18))
                .overlay(Capsule().stroke(color.opacity(0.45), lineWidth: 1))
        )
    }

    private func timeLabel(for action: PlanActionModel) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE HH:mm"
        let start = f.string(from: action.startsAt)
        let durSec = action.endsAt.timeIntervalSince(action.startsAt)
        if durSec < 60 { return start }            // point event
        let h = Int(durSec) / 3600
        let m = (Int(durSec) % 3600) / 60
        let dur = h > 0 ? "\(h)h\(m > 0 ? "\(m)m" : "")" : "\(m)m"
        return "\(start) · \(dur)"
    }

    private func currentCard(_ action: PlanActionModel) -> some View {
        VStack(spacing: 6) {
            Text("NOW")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(kindColor(action.kind))
                .tracking(1.0)
            Image(systemName: action.kind.sfSymbol)
                .font(.system(size: 32))
                .foregroundStyle(kindColor(action.kind))
            Text(action.kind.displayName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(remainingText(for: action))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(kindColor(action.kind).opacity(0.2))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(kindColor(action.kind).opacity(0.5), lineWidth: 1)
        )
    }

    private func upcomingCard(_ action: PlanActionModel) -> some View {
        VStack(spacing: 6) {
            Text("NEXT")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .tracking(1.0)
            Image(systemName: action.kind.sfSymbol)
                .font(.system(size: 28))
                .foregroundStyle(kindColor(action.kind))
            Text(action.kind.displayName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(startingText(for: action))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
    }

    private func nextChip(_ action: PlanActionModel) -> some View {
        HStack(spacing: 4) {
            Image(systemName: action.kind.sfSymbol)
                .foregroundStyle(kindColor(action.kind))
            Text("Next: \(action.kind.displayName)")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    private var tripLabel: some View {
        Text("\(trip.originIATA) → \(trip.destinationIATA)")
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.4))
    }

    private func remainingText(for action: PlanActionModel) -> String {
        let s = Int(max(0, action.endsAt.timeIntervalSince(now)))
        let h = s / 3600
        let m = (s % 3600) / 60
        return h > 0 ? "\(h)h \(m)m left" : "\(m)m left"
    }

    private func startingText(for action: PlanActionModel) -> String {
        let s = Int(max(0, action.startsAt.timeIntervalSince(now)))
        let h = s / 3600
        let m = (s % 3600) / 60
        if h >= 24 { return "in \(h / 24)d" }
        return h > 0 ? "in \(h)h \(m)m" : "in \(m)m"
    }

    private func kindColor(_ kind: ActionKind) -> Color {
        switch kind {
        case .sleep: return Color(red: 0.45, green: 0.55, blue: 0.95)
        case .nap: return Color(red: 0.55, green: 0.62, blue: 0.85)
        case .sleepIfPossible: return Color(red: 0.50, green: 0.58, blue: 0.85)
        case .seekLight: return Color(red: 0.98, green: 0.76, blue: 0.14)
        case .avoidLight: return Color(red: 0.55, green: 0.58, blue: 0.70)
        case .caffeineOK: return Color(red: 0.78, green: 0.55, blue: 0.30)
        case .caffeineAvoid: return Color(red: 0.55, green: 0.40, blue: 0.38)
        case .melatonin: return Color(red: 0.70, green: 0.48, blue: 0.98)
        case .meal: return Color(red: 0.85, green: 0.50, blue: 0.38)
        case .exercise: return Color(red: 0.30, green: 0.70, blue: 0.55)
        }
    }
}

struct WatchEmptyView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "airplane")
                .font(.system(size: 28))
                .foregroundStyle(Color.orange)
                .rotationEffect(.degrees(-30))
            Text("No trip")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
            Text("Plan one on iPhone to see advice here.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
