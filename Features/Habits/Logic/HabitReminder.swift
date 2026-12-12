import Foundation
import SwiftData
import UserNotifications

/// إعدادات ساعات الهدوء للتذكيرات.
struct QuietHoursConfig: Equatable, Sendable {
    var isEnabled: Bool
    var startMinutes: Int
    var endMinutes: Int

    static func load(defaults: UserDefaults = .standard) -> QuietHoursConfig {
        let enabled = defaults.bool(forKey: AppSettingsKeys.quietHoursEnabled)
        let start = defaults.object(forKey: AppSettingsKeys.quietStartMinutes) as? Int ?? (22 * 60)
        let end = defaults.object(forKey: AppSettingsKeys.quietEndMinutes) as? Int ?? (7 * 60)
        return QuietHoursConfig(isEnabled: enabled, startMinutes: start, endMinutes: end)
    }

    /// هل تقع الدقيقة المعطاة (0..<1440) داخل فترة الهدوء؟ يدعم الفترات الممتدة عبر منتصف الليل.
    func contains(minutes: Int) -> Bool {
        guard isEnabled else { return false }
        let m = ((minutes % 1440) + 1440) % 1440
        let s = ((startMinutes % 1440) + 1440) % 1440
        let e = ((endMinutes % 1440) + 1440) % 1440
        if s == e { return false }
        if s < e {
            return m >= s && m < e
        } else {
            return m >= s || m < e
        }
    }
}

/// تخزين أوقات التذكير الإضافية لكل عادة (تذكيرات متعددة للعادة الواحدة).
enum HabitReminderPersistence {
    private static let storageKey = "phase07.habit.extraReminders.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [String: [Int]] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: [Int]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAll(_ dict: [String: [Int]], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        defaults.set(data, forKey: storageKey)
    }

    static func extraReminders(for habitID: UUID, defaults: UserDefaults = .standard) -> [Int] {
        (loadAll(defaults: defaults)[habitID.uuidString] ?? [])
            .filter { (0..<1440).contains($0) }
            .sorted()
    }

    static func setExtraReminders(_ minutesList: [Int], for habitID: UUID, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        let cleaned = Array(Set(minutesList.filter { (0..<1440).contains($0) })).sorted()
        if cleaned.isEmpty {
            all.removeValue(forKey: habitID.uuidString)
        } else {
            all[habitID.uuidString] = cleaned
        }
        saveAll(all, defaults: defaults)
    }

    static func allReminders(for habit: Habit, defaults: UserDefaults = .standard) -> [Int] {
        var combined: [Int] = []
        if let primary = habit.reminderMinutes, (0..<1440).contains(primary) {
            combined.append(primary)
        }
        combined.append(contentsOf: extraReminders(for: habit.id, defaults: defaults))
        return Array(Set(combined)).sorted()
    }
}

/// جدولة تذكيرات العادات محلياً مع دعم التذكيرات المتعددة، ساعات الهدوء، والتأجيل (Snooze).
@MainActor
enum HabitReminder {
    private static let prefix = "habit."
    private static let snoozePrefix = "habit.snooze."
    private static let daysAhead = 7
    private static let globalBudget = 60

    static let categoryIdentifier = "HABIT_REMINDER_CATEGORY"
    static let actionComplete = "COMPLETE_HABIT"
    static let actionSnooze15 = "SNOOZE_15"
    static let actionSnooze60 = "SNOOZE_60"

    private static var center: UNUserNotificationCenter {
        UNUserNotificationCenter.current()
    }

    /// تسجيل فئة الإشعارات التفاعلية (تم الإنجاز / تأجيل 15 دقيقة / تأجيل ساعة).
    static func registerCategories() {
        let complete = UNNotificationAction(
            identifier: actionComplete,
            title: "تم الإنجاز",
            options: []
        )
        let snooze15 = UNNotificationAction(
            identifier: actionSnooze15,
            title: "تأجيل 15 دقيقة",
            options: []
        )
        let snooze60 = UNNotificationAction(
            identifier: actionSnooze60,
            title: "تأجيل ساعة",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [complete, snooze15, snooze60],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    // MARK: - الصلاحيات

    static func requestAuthorization() async -> Bool {
        let settings = await center.notificationSettings()

        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return true
        #if os(iOS)
        case .ephemeral:
            return true
        #endif
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    private static func isAuthorized() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        #if os(iOS)
        return status == .authorized || status == .provisional || status == .ephemeral
        #else
        return status == .authorized || status == .provisional
        #endif
    }

    // MARK: - الجدولة

    static func refreshAll(
        habits: [Habit],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) async {
        guard await isAuthorized() else { return }

        let pending = await pendingRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !$0.hasPrefix(snoozePrefix) }
        let externalCount = pending.count - ours.count

        let budget = max(0, globalBudget - externalCount)
        let plan = candidates(habits: habits, now: now, calendar: calendar, limit: budget, defaults: defaults)

        for item in plan {
            await add(habit: item.habit, day: item.day, minutes: item.minutes, calendar: calendar, now: now)
        }

        let desired = Set(plan.map { identifier(for: $0.habit.id, day: $0.day, minutes: $0.minutes) })
        let stale = ours.filter { !desired.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }

    static func refresh(
        habit: Habit,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) async {
        guard await isAuthorized() else { return }

        let pending = await pendingRequests()
        let target = identifierPrefix(for: habit.id)
        let replacing = pending.map(\.identifier).filter { $0.hasPrefix(target) }
        let otherCount = pending.count - replacing.count

        let budget = max(0, globalBudget - otherCount)
        let plan = candidates(habits: [habit], now: now, calendar: calendar, limit: budget, defaults: defaults)
        for item in plan {
            await add(habit: item.habit, day: item.day, minutes: item.minutes, calendar: calendar, now: now)
        }

        let desired = Set(plan.map { identifier(for: $0.habit.id, day: $0.day, minutes: $0.minutes) })
        let stale = replacing.filter { !desired.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }

    static func removePending(for habitID: UUID) async {
        let pending = await pendingRequests()
        let target = identifierPrefix(for: habitID)
        let snoozeTarget = "\(snoozePrefix)\(habitID.uuidString)."
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(target) || $0.hasPrefix(snoozeTarget) }
        guard !ours.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ours)
    }

    /// تأجيل تذكير لمرة واحدة بعد عدد محدد من الدقائق (Snooze).
    static func scheduleSnooze(
        habitID: UUID,
        habitName: String,
        delayMinutes: Int,
        now: Date = .now
    ) async {
        guard await isAuthorized() else { return }
        let interval = TimeInterval(max(delayMinutes, 1) * 60)
        let isPrivate = isPrivateRecoveryHabit(habitID)
        let content = UNMutableNotificationContent()
        content.title = isPrivate ? "تذكير شخصي مؤجّل" : "تذكير مؤجّل: «\(habitName)»"
        content.body = isPrivate ? "لديك متابعة خاصة داخل التطبيق." : "حان وقت إنجاز العادة الآن."
        content.sound = NotificationSoundService.notificationSound(for: .general)
        content.threadIdentifier = "habits"
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = isPrivate ? ["habitID": habitID.uuidString] : ["habitID": habitID.uuidString, "habitName": habitName]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let id = "\(snoozePrefix)\(habitID.uuidString).\(Int(now.timeIntervalSince1970))"
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await center.add(request)
    }

    // MARK: - التخطيط

    struct ScheduledCandidate {
        let habit: Habit
        let day: DayKey
        let minutes: Int
    }

    static func candidates(
        habits: [Habit],
        now: Date,
        calendar: Calendar,
        limit: Int,
        defaults: UserDefaults = .standard
    ) -> [ScheduledCandidate] {
        guard limit > 0 else { return [] }

        let today = DayKey(date: now, timeZone: calendar.timeZone)
        let quietHours = QuietHoursConfig.load(defaults: defaults)
        var plan: [ScheduledCandidate] = []

        outer: for offset in 0..<daysAhead {
            let day = today.adding(days: offset)

            for habit in habits {
                guard !HabitManagementPersistence.isArchived(habit.id, defaults: defaults) else { continue }
                guard habit.existed(on: day),
                      habit.isScheduled(on: day),
                      !habit.isPaused(on: day),
                      !habit.isCompleted(on: day) else { continue }
                if let weekly = HabitProgressService.weeklyProgress(for: habit, endingOn: day, defaults: defaults),
                   weekly.done >= weekly.target {
                    continue
                }

                let times = HabitReminderPersistence.allReminders(for: habit, defaults: defaults)
                for minutes in times {
                    guard plan.count < limit else { break outer }
                    guard !quietHours.contains(minutes: minutes) else { continue }
                    guard let fireDate = fireDate(minutes: minutes, on: day, calendar: calendar),
                          fireDate > now else { continue }

                    plan.append(ScheduledCandidate(habit: habit, day: day, minutes: minutes))
                }
            }
        }

        return plan
    }

    private static func add(
        habit: Habit,
        day: DayKey,
        minutes: Int,
        calendar: Calendar,
        now: Date
    ) async {
        guard (0..<1440).contains(minutes),
              let fireDate = fireDate(minutes: minutes, on: day, calendar: calendar),
              fireDate > now else { return }

        let isPrivate = isPrivateRecoveryHabit(habit.id)
        let content = UNMutableNotificationContent()
        content.title = isPrivate ? "تذكير شخصي" : "حان وقت «\(habit.name)»"
        content.body = isPrivate ? "لديك متابعة خاصة داخل التطبيق." : "خطوة صغيرة اليوم تصنع فرقاً كبيراً. اضغط لإنجاز العادة."
        content.sound = NotificationSoundService.notificationSound(for: .general)
        content.threadIdentifier = "habits"
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = isPrivate ? ["habitID": habit.id.uuidString] : ["habitID": habit.id.uuidString, "habitName": habit.name]

        var components = calendar.dateComponents([.year, .month, .day], from: fireDate)
        components.hour = minutes / 60
        components.minute = minutes % 60

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: identifier(for: habit.id, day: day, minutes: minutes),
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
        } catch {
            #if DEBUG
            print("تعذّرت جدولة تذكير العادة \(habit.id): \(error)")
            #endif
        }
    }

    static func fireDate(
        minutes: Int,
        on day: DayKey,
        calendar: Calendar
    ) -> Date? {
        let clamped = min(max(minutes, 0), 1439)
        let noon = day.date(in: calendar.timeZone)
        return calendar.date(
            bySettingHour: clamped / 60,
            minute: clamped % 60,
            second: 0,
            of: noon
        )
    }

    // MARK: - مساعدات

    private static func pendingRequests() async -> [UNNotificationRequest] {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                continuation.resume(returning: requests)
            }
        }
    }

    private static func identifierPrefix(for habitID: UUID) -> String {
        "\(prefix)\(habitID.uuidString)."
    }

    private static func identifier(for habitID: UUID, day: DayKey, minutes: Int) -> String {
        let stamp = day.rawValue.replacingOccurrences(of: "-", with: "")
        return "\(identifierPrefix(for: habitID))\(stamp).\(minutes)"
    }

    static func minutes(from date: Date, calendar: Calendar = .gregorian()) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 8) * 60 + (parts.minute ?? 0)
    }

    static func date(fromMinutes minutes: Int, calendar: Calendar = .gregorian()) -> Date {
        let clamped = min(max(minutes, 0), 1439)
        let now = Date.now
        return calendar.date(
            bySettingHour: clamped / 60,
            minute: clamped % 60,
            second: 0,
            of: now
        ) ?? now
    }

    static func formatted(minutes: Int, locale: Locale? = nil) -> String {
        let date = date(fromMinutes: minutes)
        return date.formatted(.dateTime.hour().minute().locale(locale ?? AppLocale.current))
    }

    private static func isPrivateRecoveryHabit(
        _ habitID: UUID,
        isNegativeKind: Bool = false,
        defaults: UserDefaults = .standard
    ) -> Bool {
        let isRecovery = isNegativeKind
            || HabitSmartPersistence.profile(for: habitID, defaults: defaults).executionMode == .recovery
            || BadHabitRecoveryPersistence.loadAllProfiles(defaults: defaults)[habitID.uuidString] != nil
            || BadHabitRecoveryPersistence.loadAllEvents(defaults: defaults)[habitID.uuidString] != nil
        guard isRecovery else { return false }
        return BadHabitRecoveryPersistence.privacySettings(defaults: defaults).hideDetailsOnLockScreen
    }
}
