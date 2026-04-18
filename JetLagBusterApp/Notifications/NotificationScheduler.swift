import Foundation
import UserNotifications
import JetLagCore

@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()

    private let center = UNUserNotificationCenter.current()

    func requestAuthorizationIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
    }

    func currentStatus() async -> SettingsView.NotificationStatus {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .granted
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .unknown
        }
    }

    func schedule(trip: TripModel) {
        clear(trip: trip)

        let now = Date()
        for action in trip.actions where action.startsAt > now {
            let content = UNMutableNotificationContent()
            content.title = title(for: action)
            content.body = body(for: action)
            content.sound = .default
            content.categoryIdentifier = "JETLAG_ACTION"

            let triggerDate = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: action.startsAt
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: triggerDate, repeats: false)
            let id = UUID().uuidString
            let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
            center.add(request) { _ in }
            action.notificationID = id
        }
    }

    func clear(trip: TripModel) {
        let ids = trip.actions.compactMap(\.notificationID)
        if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
    }

    func sendTestNotification() async {
        let content = UNMutableNotificationContent()
        content.title = "JetLagBuster"
        content.body = "Notifications are working! You'll see reminders like this when it's time to act."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(identifier: "test-\(UUID().uuidString)", content: content, trigger: trigger)
        try? await center.add(request)
    }

    // MARK: - Copy

    private func title(for action: PlanActionModel) -> String {
        switch action.kind {
        case .sleep: return "Sleep window opens"
        case .nap: return "Nap time"
        case .sleepIfPossible: return "Rest if you can"
        case .seekLight: return "Seek bright light now"
        case .avoidLight: return "Dim the lights"
        case .caffeineOK: return "Caffeine window open"
        case .caffeineAvoid: return "Avoid caffeine now"
        case .melatonin: return "Take melatonin"
        }
    }

    private func body(for action: PlanActionModel) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        let until = f.string(from: action.endsAt)
        switch action.kind {
        case .sleep: return "Aim to sleep until \(until). Dark room, no screens."
        case .nap: return "Quick nap until \(until). Eyemask on, cabin dark."
        case .sleepIfPossible: return "Optional rest window until \(until). Sleep only if you're tired."
        case .seekLight: return "2-hour window until \(until). Outdoor light preferred."
        case .avoidLight: return "Stay in dim light until \(until). Sunglasses if outside."
        case .caffeineOK: return "Caffeine is fine until \(until)."
        case .caffeineAvoid: return "Skip caffeine until bedtime."
        case .melatonin: return "Take 0.5 mg fast-release melatonin now."
        }
    }
}
