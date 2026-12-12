import Foundation
import UserNotifications

/// جدولة إشعارات أذكار الصباح والمساء مع ربط عميق يفتح قائمة الأذكار مباشرة عند النقر.
@MainActor
enum AdhkarReminderService {
    static let morningNotificationID = "personalos.adhkar.morning"
    static let eveningNotificationID = "personalos.adhkar.evening"

    static func syncFromDefaults(defaults: UserDefaults = .standard) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let isAuthorized: Bool = {
            #if os(iOS)
            return settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral
            #else
            return settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
            #endif
        }()
        guard isAuthorized else { return }

        let morningEnabled = defaults.object(forKey: AppSettingsKeys.adhkarMorningEnabled) as? Bool ?? true
        let morningMinutes = defaults.object(forKey: AppSettingsKeys.adhkarMorningMinutes) as? Int ?? (6 * 60)
        let eveningEnabled = defaults.object(forKey: AppSettingsKeys.adhkarEveningEnabled) as? Bool ?? true
        let eveningMinutes = defaults.object(forKey: AppSettingsKeys.adhkarEveningMinutes) as? Int ?? (17 * 60 + 30)

        center.removePendingNotificationRequests(withIdentifiers: [morningNotificationID, eveningNotificationID])

        if morningEnabled {
            await scheduleDaily(
                id: morningNotificationID,
                period: .morning,
                minutes: morningMinutes,
                title: "أذكار الصباح",
                body: "ابدأ يومك بحفظ الله وطمأنينة القلب. اضغط لفتح قائمة الأذكار والعداد.",
                defaults: defaults
            )
        }

        if eveningEnabled {
            await scheduleDaily(
                id: eveningNotificationID,
                period: .evening,
                minutes: eveningMinutes,
                title: "أذكار المساء",
                body: "حان وقت أذكار المساء والتحصين. اضغط لفتح قائمة الأذكار.",
                defaults: defaults
            )
        }
    }

    private static func scheduleDaily(
        id: String,
        period: AdhkarPeriod,
        minutes: Int,
        title: String,
        body: String,
        defaults: UserDefaults
    ) async {
        let clamped = min(max(minutes, 0), 1439)
        var components = DateComponents()
        components.hour = clamped / 60
        components.minute = clamped % 60

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = NotificationSoundService.notificationSound(for: .adhkar, defaults: defaults)
        content.threadIdentifier = "adhkar"
        content.userInfo = [
            "section": "adhkar",
            "period": period.rawValue
        ]

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
