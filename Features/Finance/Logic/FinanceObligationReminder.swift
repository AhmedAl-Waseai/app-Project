import Foundation
import SwiftData
import UserNotifications

/// إعدادات تذكيرات الالتزامات (UserDefaults بنمط باقي الوحدات).
nonisolated struct FinanceObligationReminderSettings: Equatable, Sendable {
    var isEnabled: Bool
    var daysBefore: Int
    var minutesOfDay: Int
    var includeAmount: Bool

    static func load(defaults: UserDefaults = .standard) -> FinanceObligationReminderSettings {
        FinanceObligationReminderSettings(
            isEnabled: defaults.bool(forKey: AppSettingsKeys.financeObligationRemindersEnabled),
            daysBefore: max(0, defaults.object(forKey: AppSettingsKeys.financeObligationReminderDaysBefore) as? Int ?? 1),
            minutesOfDay: min(1439, max(0, defaults.object(forKey: AppSettingsKeys.financeObligationReminderMinutes) as? Int ?? 9 * 60)),
            includeAmount: defaults.bool(forKey: AppSettingsKeys.financeObligationReminderIncludeAmount)
        )
    }
}

nonisolated enum FinanceObligationReminderKind: String, Sendable {
    case before
    case due
}

nonisolated struct FinanceObligationReminderContent: Equatable, Sendable {
    let title: String
    let body: String
}

nonisolated struct FinanceObligationReminderCandidate: Sendable {
    let obligationID: UUID
    let kind: FinanceObligationReminderKind
    let fireDate: Date
    let title: String
    let amount: Double
    let dueDate: Date
    let identifier: String
}

/// جدولة تذكيرات الالتزامات محلياً، مع حد واضح حتى لا تزاحم بقية الأقسام.
@MainActor
enum FinanceObligationReminder {
    static let prefix = "finance.obligation."
    /// أقرب 10 التزامات، وبحد أقصى تذكيرين لكل التزام.
    static let maxObligations = 10
    static let maxRequests = 20
    static let horizonDays = 60
    /// حد iOS هو 64 إشعاراً معلّقاً لكل التطبيق.
    static let globalPendingLimit = 64

    private static var center: UNUserNotificationCenter {
        UNUserNotificationCenter.current()
    }

    static func identifier(obligationID: UUID, kind: FinanceObligationReminderKind) -> String {
        "\(prefix)\(obligationID.uuidString).\(kind.rawValue)"
    }

    /// منشئ المحتوى النقي: قابل للاختبار دون طلب صلاحية إشعارات.
    static func content(
        title: String,
        amount: Double,
        dueDate: Date,
        kind: FinanceObligationReminderKind,
        isPrivacyLocked: Bool,
        includeAmount: Bool,
        isEnglish: Bool,
        calendar: Calendar = .gregorian()
    ) -> FinanceObligationReminderContent {
        if isPrivacyLocked {
            return FinanceObligationReminderContent(
                title: isEnglish ? "Finance reminder" : "تذكير مالي",
                body: kind == .due
                    ? (isEnglish ? "A financial obligation is due today." : "لديك التزام مالي مستحق اليوم.")
                    : (isEnglish ? "A financial obligation is coming up." : "لديك التزام مالي قريب.")
            )
        }

        var body: String
        if kind == .due {
            body = isEnglish ? "Due today" : "مستحق اليوم"
        } else {
            let dateText = dueDate.formatted(
                .dateTime.day().month(.wide).locale(AppLocale.current)
            )
            body = isEnglish ? "Due \(dateText)" : "يستحق في \(dateText)"
        }

        if includeAmount {
            body += " · \(FinanceAnalyticsEngine.formattedAmount(amount))"
        }

        return FinanceObligationReminderContent(title: title, body: body)
    }

    /// يبني مرشحي التذكير لأقرب الالتزامات غير المدفوعة داخل الأفق.
    static func candidates(
        obligations: [FinanceObligation],
        settings: FinanceObligationReminderSettings,
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [FinanceObligationReminderCandidate] {
        guard settings.isEnabled else { return [] }

        let today = calendar.startOfDay(for: now)
        guard let horizonEnd = calendar.date(byAdding: .day, value: horizonDays, to: today) else {
            return []
        }

        let nearest = obligations
            .filter { !$0.isPaid }
            .filter { obligation in
                let dueDay = calendar.startOfDay(for: obligation.dueDate)
                return dueDay >= today && dueDay <= horizonEnd
            }
            .sorted { $0.dueDate < $1.dueDate }
            .prefix(maxObligations)

        let hour = settings.minutesOfDay / 60
        let minute = settings.minutesOfDay % 60
        var result: [FinanceObligationReminderCandidate] = []

        for obligation in nearest {
            let dueDay = calendar.startOfDay(for: obligation.dueDate)
            guard let dueFire = calendar.date(
                bySettingHour: hour,
                minute: minute,
                second: 0,
                of: dueDay
            ) else { continue }

            if settings.daysBefore > 0,
               let beforeFire = calendar.date(byAdding: .day, value: -settings.daysBefore, to: dueFire),
               beforeFire > now {
                result.append(
                    FinanceObligationReminderCandidate(
                        obligationID: obligation.id,
                        kind: .before,
                        fireDate: beforeFire,
                        title: obligation.title,
                        amount: obligation.amount,
                        dueDate: obligation.dueDate,
                        identifier: identifier(obligationID: obligation.id, kind: .before)
                    )
                )
            }

            if dueFire > now {
                result.append(
                    FinanceObligationReminderCandidate(
                        obligationID: obligation.id,
                        kind: .due,
                        fireDate: dueFire,
                        title: obligation.title,
                        amount: obligation.amount,
                        dueDate: obligation.dueDate,
                        identifier: identifier(obligationID: obligation.id, kind: .due)
                    )
                )
            }
        }

        return result.sorted { $0.fireDate < $1.fireDate }
    }

    /// يحدد ما يجب جدولته فعلياً ضمن الميزانية المتاحة.
    static func plannedCandidates(
        obligations: [FinanceObligation],
        settings: FinanceObligationReminderSettings,
        budget: Int,
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [FinanceObligationReminderCandidate] {
        let all = candidates(obligations: obligations, settings: settings, now: now, calendar: calendar)
        return Array(all.prefix(max(0, min(budget, maxRequests))))
    }

    static func pendingIdentifiers() async -> [String] {
        let pending = await center.pendingNotificationRequests()
        return pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
    }

    static func staleIdentifiers(pending: [String], desired: [String]) -> [String] {
        let desiredSet = Set(desired)
        return pending.filter { $0.hasPrefix(prefix) && !desiredSet.contains($0) }
    }

    /// يطلب الصلاحية عند تفعيل المستخدم للتذكير فقط.
    static func requestAuthorization() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        switch status {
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

    /// يحدّث كل تذكيرات الالتزامات. لا يطلب صلاحية، ويحترم الإشعارات المعلّقة الأخرى.
    static func refreshAll(
        obligations: [FinanceObligation],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard,
        startupDelayMilliseconds: Int = 0
    ) async {
        if startupDelayMilliseconds > 0 {
            try? await Task.sleep(for: .milliseconds(startupDelayMilliseconds))
        }

        let settings = FinanceObligationReminderSettings.load(defaults: defaults)
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        let external = pending.count - ours.count

        guard settings.isEnabled, await isAuthorized() else {
            if !ours.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: ours)
            }
            return
        }

        let available = max(0, globalPendingLimit - external)
        let plan = plannedCandidates(
            obligations: obligations,
            settings: settings,
            budget: available,
            now: now,
            calendar: calendar
        )

        let desired = plan.map(\.identifier)
        let stale = staleIdentifiers(pending: ours, desired: desired)
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }

        let isLocked = defaults.bool(forKey: AppSettingsKeys.financePrivacyLockEnabled)
        let isEnglish = AppLanguage.current(defaults: defaults) == .english
        let sound = NotificationSoundService.notificationSound(for: .general, defaults: defaults)

        for candidate in plan {
            let content = content(
                title: candidate.title,
                amount: candidate.amount,
                dueDate: candidate.dueDate,
                kind: candidate.kind,
                isPrivacyLocked: isLocked,
                includeAmount: settings.includeAmount,
                isEnglish: isEnglish,
                calendar: calendar
            )
            let notification = UNMutableNotificationContent()
            notification.title = content.title
            notification.body = content.body
            notification.sound = sound
            notification.userInfo = [
                "financeObligationID": candidate.obligationID.uuidString,
                "kind": candidate.kind.rawValue
            ]

            let components = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: candidate.fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: candidate.identifier,
                content: notification,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    /// يجلب الالتزامات من السياق ثم يجدول. يُستدعى بعد الإضافة/التعديل/الدفع/التراجع/الحذف.
    static func refresh(in context: ModelContext, startupDelayMilliseconds: Int = 0) async {
        let obligations = (try? context.fetch(FetchDescriptor<FinanceObligation>())) ?? []
        await refreshAll(obligations: obligations, startupDelayMilliseconds: startupDelayMilliseconds)
    }
}
