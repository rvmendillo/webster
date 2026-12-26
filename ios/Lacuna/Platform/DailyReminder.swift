import LacunaKit
import UserNotifications

/// One notification a day, made on the phone.
@MainActor
final class DailyReminder: Reminders {
    private static let name = "daily"

    func set(_ minute: Int?) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.name])
        guard let minute else { return true }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = Logo.name
        content.body = "A few words are waiting. \(Logo.tagline)"
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minute / 60, minute: minute % 60), repeats: true)
        do {
            try await center.add(UNNotificationRequest(identifier: Self.name, content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }
}
