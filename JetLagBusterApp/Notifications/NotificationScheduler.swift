import Foundation
import UserNotifications
import JetLagCore

/// Bridges UNUserNotificationCenter to the app.
/// Without this, notifications scheduled while the app is in the foreground are
/// silently dropped from the UI (iOS default). That broke the "Send test notification"
/// button — the request was registered, but never displayed because the app was open.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = NotificationDelegate()

    /// Show banners + play sound even when the app is foregrounded.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .list, .sound, .badge]
    }

    /// Handle taps on notifications. For now we just clear the badge — the app
    /// will land on the Today screen which already shows the current action.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        try? await UNUserNotificationCenter.current().setBadgeCount(0)
    }
}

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

    /// Fires a test notification ~2s in the future. If permission was never requested,
    /// asks for it first. Surfaces errors via `print` for debugging in TestFlight logs.
    @discardableResult
    func sendTestNotification() async -> Bool {
        // Make sure we have permission before scheduling — silent failure here is the
        // most common reason "test notification" appears to do nothing.
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        }
        let post = await center.notificationSettings()
        guard post.authorizationStatus == .authorized
                || post.authorizationStatus == .provisional
                || post.authorizationStatus == .ephemeral else {
            print("[NotificationScheduler] test notification skipped — auth status \(post.authorizationStatus.rawValue)")
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "JetLagBuster"
        content.body = "Notifications are working! You'll see reminders like this when it's time to act."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(identifier: "test-\(UUID().uuidString)", content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            print("[NotificationScheduler] test notification failed: \(error)")
            return false
        }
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
        case .meal: return "Anchor meal time"
        case .exercise: return "Exercise window"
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
        case .meal: return "Eat a real meal now to entrain your peripheral clocks to local time."
        case .exercise: return "Window until \(until). 20–30 min aerobic activity reinforces the shift."
        }
    }
}
