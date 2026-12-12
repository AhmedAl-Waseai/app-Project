import Foundation
import SwiftUI
import UserNotifications
import AppIntents
#if os(iOS) && canImport(AlarmKit)
import AlarmKit
#endif

#if os(iOS) && canImport(AlarmKit)
@available(iOS 26.0, *)
nonisolated struct SleepAlarmMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
struct OpenSleepChallengeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "فتح تحدي الاستيقاظ"
    static var openAppWhenRun: Bool = true

    init() {}

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            NotificationCenter.default.post(name: .sleepChallengeAlarmTriggered, object: nil)
        }
        return .result()
    }
}
#endif

/// جدولة تذكيرات موعد النوم محلياً ومنبه الاستيقاظ الذكي عبر AlarmKit على iOS 26+/27+.
@MainActor
enum SleepReminderService {
    private static let prefix = "sleep.bedtime."
    private static let alarmNotificationID = "sleep.alarm.daily"
    private static let alarmIDDefaultsKey = "sleep.challengeAlarmUUID"
    private static let daysAhead = 7

    private static var center: UNUserNotificationCenter {
        UNUserNotificationCenter.current()
    }

    static func syncChallengeAlarmFromDefaults() async {
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: "sleep.challengeAlarmEnabled")
        let wakeMinutes = defaults.object(forKey: "sleep.challengeWakeMinutes") as? Int ?? (6 * 60 + 30)
        let difficulty = defaults.string(forKey: "sleep.challengeDifficulty") ?? "متوسط"
        _ = await syncChallengeAlarm(enabled: enabled, wakeMinutes: wakeMinutes, difficultyTitle: difficulty)
    }

    /// يجدول أو يلغي منبه الاستيقاظ اليومي (AlarmKit على iOS 26+/27+، وإشعار متكرر كبديل على macOS).
    /// يرجع رسالة حالة قصيرة إن تعذّر التفعيل (مثل رفض الإذن)، أو `nil` عند النجاح.
    @discardableResult
    static func syncChallengeAlarm(
        enabled: Bool,
        wakeMinutes: Int,
        difficultyTitle: String
    ) async -> String? {
        let isEnglish = AppLanguage.current() == .english
        let clampedMinutes = ((wakeMinutes % 1440) + 1440) % 1440
        let hour = clampedMinutes / 60
        let minute = clampedMinutes % 60

        #if os(iOS) && canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let manager = AlarmManager.shared
            if let raw = UserDefaults.standard.string(forKey: alarmIDDefaultsKey),
               let existingID = UUID(uuidString: raw) {
                try? manager.cancel(id: existingID)
            }

            guard enabled else {
                center.removePendingNotificationRequests(withIdentifiers: [alarmNotificationID])
                return nil
            }

            do {
                let authState: AlarmManager.AuthorizationState
                switch manager.authorizationState {
                case .notDetermined:
                    authState = try await manager.requestAuthorization()
                default:
                    authState = manager.authorizationState
                }

                guard authState == .authorized else {
                    return isEnglish
                        ? "Alarm permission is disabled. Enable Alarms in iPhone Settings."
                        : "صلاحية المنبه غير مفعّلة. فعّلها من إعدادات الآيفون ليعمل المنبه."
                }

                let alarmID: UUID = {
                    if let raw = UserDefaults.standard.string(forKey: alarmIDDefaultsKey),
                       let parsed = UUID(uuidString: raw) {
                        return parsed
                    }
                    let fresh = UUID()
                    UserDefaults.standard.set(fresh.uuidString, forKey: alarmIDDefaultsKey)
                    return fresh
                }()

                let schedule = Alarm.Schedule.relative(
                    Alarm.Schedule.Relative(
                        time: Alarm.Schedule.Relative.Time(hour: hour, minute: minute),
                        repeats: .weekly([.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday])
                    )
                )

                let alertTitle = isEnglish
                    ? "Wake Up · \(difficultyTitle)"
                    : "حان وقت الاستيقاظ · \(difficultyTitle)"

                let alert = AlarmPresentation.Alert(
                    title: LocalizedStringResource(stringLiteral: alertTitle),
                    stopButton: AlarmButton(
                        text: LocalizedStringResource(stringLiteral: isEnglish ? "Stop" : "إيقاف"),
                        textColor: .white,
                        systemImageName: "stop.circle.fill"
                    ),
                    secondaryButton: AlarmButton(
                        text: LocalizedStringResource(stringLiteral: isEnglish ? "Challenge" : "حل التحدي"),
                        textColor: .white,
                        systemImageName: "brain.head.profile"
                    ),
                    secondaryButtonBehavior: .custom
                )

                let attributes = AlarmAttributes<SleepAlarmMetadata>(
                    presentation: AlarmPresentation(alert: alert),
                    metadata: SleepAlarmMetadata(),
                    tintColor: AppColors.luminousAmber
                )

                let config = AlarmManager.AlarmConfiguration<SleepAlarmMetadata>.alarm(
                    schedule: schedule,
                    attributes: attributes,
                    secondaryIntent: OpenSleepChallengeIntent()
                )

                _ = try await manager.schedule(id: alarmID, configuration: config)
                return nil
            } catch {
                return isEnglish
                    ? "Could not schedule AlarmKit alarm: \(error.localizedDescription)"
                    : "تعذّرت جدولة المنبه: \(error.localizedDescription)"
            }
        }
        #endif

        // Fallback (macOS or pre-iOS 26)
        center.removePendingNotificationRequests(withIdentifiers: [alarmNotificationID])
        guard enabled else { return nil }

        let granted = await HabitReminder.requestAuthorization()
        guard granted else {
            return isEnglish
                ? "Notification permission is disabled in System Settings."
                : "صلاحية الإشعارات غير مفعّلة في إعدادات النظام."
        }

        let content = UNMutableNotificationContent()
        content.title = isEnglish ? "Wake-Up Challenge" : "منبه الاستيقاظ · \(difficultyTitle)"
        content.body = isEnglish
            ? "Tap to solve the challenge and log your wake-up."
            : "اضغط لحل اللغز وإيقاف المنبه وتسجيل استيقاظك."
        content.sound = .default
        content.userInfo = ["section": "sleep", "action": "challengeAlarm"]

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: alarmNotificationID, content: content, trigger: trigger)
        try? await center.add(request)
        return nil
    }

    static func refresh(
        schedules: [SleepScheduleSnapshot],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) async {
        let settings = await center.notificationSettings()
        #if os(iOS)
        let authorized = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
            || settings.authorizationStatus == .ephemeral
        #else
        let authorized = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
        #endif
        guard authorized else { return }

        let pending = await pendingRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        if !ours.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ours)
        }

        let today = DayKey(date: now, timeZone: calendar.timeZone)
        let isEnglish = AppLanguage.current() == .english

        for offset in 0..<daysAhead {
            let bedDay = today.adding(days: offset)
            let wakeDay = bedDay.adding(days: 1)
            let target = SleepCalculationService.effectiveSchedule(
                forWeekday: wakeDay.weekday,
                from: schedules
            )

            guard target.isEnabled, target.bedtimeReminderEnabled else { continue }

            let bedDate = SleepCalculationService.wallClockDate(
                on: bedDay,
                minutes: target.targetBedtimeMinutes,
                calendar: calendar
            )
            let fireDate = bedDate.addingTimeInterval(-TimeInterval(target.bedtimeReminderLeadMinutes * 60))
            guard fireDate > now else { continue }

            let content = UNMutableNotificationContent()
            let bedClock = SleepCalculationService.formattedClock(
                minutes: target.targetBedtimeMinutes,
                calendar: calendar
            )
            content.title = isEnglish ? "Wind down for sleep" : "حان وقت الاستعداد للنوم"
            content.body = isEnglish
                ? "Target bedtime is \(bedClock). Start your wind-down routine."
                : "موعد نومك المستهدف \(bedClock). ابدأ روتين ما قبل النوم بهدوء."
            content.sound = .default
            content.threadIdentifier = "sleep"
            content.userInfo = ["section": "sleep"]

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let id = "\(prefix)\(bedDay.rawValue)"
            let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    private static func pendingRequests() async -> [UNNotificationRequest] {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                continuation.resume(returning: requests)
            }
        }
    }
}
