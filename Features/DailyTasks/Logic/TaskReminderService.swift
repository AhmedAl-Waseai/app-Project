import Foundation
import UserNotifications

/// خدمة جدولة وإلغاء التذكيرات الفعلية للمهام اليومية عبر `UNUserNotificationCenter`.
@MainActor
enum TaskReminderService {
    private static let identifierPrefix = "personalos.task."

    static func identifier(for taskID: UUID) -> String {
        "\(identifierPrefix)\(taskID.uuidString)"
    }

    static func schedule(
        for task: DailyTask,
        reminderMinutes: Int?,
        defaults: UserDefaults = .standard
    ) async {
        let center = UNUserNotificationCenter.current()
        let id = identifier(for: task.id)
        center.removePendingNotificationRequests(withIdentifiers: [id])

        guard !task.isDone, let reminderMinutes else { return }
        guard !NotificationSoundService.isChannelMuted(.tasks, defaults: defaults) else { return }

        let settings = await center.notificationSettings()
        let authorized = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
        guard authorized else { return }

        let cal = Calendar.gregorian()
        let dayStart = cal.startOfDay(for: task.day)
        let hour = max(0, min(23, reminderMinutes / 60))
        let minute = max(0, min(59, reminderMinutes % 60))
        guard let fireDate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: dayStart),
              fireDate > Date.now else {
            return
        }

        if NotificationSoundService.isWithinQuietHours(minutesOfDay: hour * 60 + minute, defaults: defaults) {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = task.title
        content.body = "موعد تنفيذ المهمة المجدول"
        content.sound = NotificationSoundService.notificationSound(for: .tasks, defaults: defaults)
        content.userInfo = [
            "section": "tasks",
            "taskID": task.id.uuidString
        ]

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await center.add(request)
    }

    static func cancel(for taskID: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [identifier(for: taskID)])
    }
}
