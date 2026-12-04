import Foundation
import UserNotifications

/// جدولة تذكيرات موعد النوم محلياً بناءً على جدول النوم المستهدف.
@MainActor
enum SleepReminderService {
    private static let prefix = "sleep.bedtime."
    private static let daysAhead = 7

    private static var center: UNUserNotificationCenter {
        UNUserNotificationCenter.current()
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
