import Foundation
import SwiftData

// MARK: - D4-B: Recommendation Lifecycle, State Persistence & Action Integration

/// حالة التوصية في دورة حياتها لدى المستخدم.
nonisolated enum RecommendationLifecycleState: String, Codable, Equatable, Sendable {
    case pending
    case accepted
    case dismissed
    case snoozed
    case executed

    var title: String {
        switch self {
        case .pending:   return "قيد المراجعة"
        case .accepted:  return "مقبولة"
        case .dismissed: return "متجاهلة"
        case .snoozed:   return "مؤجلة"
        case .executed:  return "تم تنفيذها"
        }
    }
}

/// خيارات التأجيل المتاحة للتوصية دون تعديل بيانات النشاط الأصلية.
nonisolated enum RecommendationSnoozeOption: String, CaseIterable, Identifiable, Codable, Sendable {
    case laterToday
    case tomorrow
    case nextWeek

    var id: String { rawValue }

    var title: String {
        switch self {
        case .laterToday: return "لاحقاً اليوم"
        case .tomorrow:   return "غداً"
        case .nextWeek:   return "الأسبوع القادم"
        }
    }

    func snoozedUntil(from now: Date, calendar: Calendar = .gregorian()) -> Date {
        switch self {
        case .laterToday:
            let plus3h = calendar.date(byAdding: .hour, value: 3, to: now) ?? now.addingTimeInterval(3 * 3600)
            let endOfDay = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: now) ?? plus3h
            return min(plus3h, endOfDay)
        case .tomorrow:
            let startToday = calendar.startOfDay(for: now)
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: startToday) ?? now.addingTimeInterval(86400)
            return calendar.date(bySettingHour: 8, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        case .nextWeek:
            let startToday = calendar.startOfDay(for: now)
            let nextWeek = calendar.date(byAdding: .day, value: 7, to: startToday) ?? now.addingTimeInterval(7 * 86400)
            return calendar.date(bySettingHour: 8, minute: 0, second: 0, of: nextWeek) ?? nextWeek
        }
    }
}

/// سجل حالة محفوظ لتوصية واحدة.
nonisolated struct RecommendationStateRecord: Codable, Equatable, Sendable {
    let dedupKey: String
    let recommendationID: String
    let targetEntityID: UUID?
    let state: RecommendationLifecycleState
    let evidenceSignature: String
    let updatedAt: Date
    let validUntil: Date?
    let snoozedUntil: Date?
    let executedActionID: String?
}

/// مخزن حالة التوصيات (القبول، التجاهل، التأجيل، ومنع تكرار التنفيذ) متوافق مع البنية الحالية دون تعديل AppSchema.
nonisolated enum RecommendationStateStore {
    static let storageKey = "personalos.intelligence.recommendationState.v1"

    static func evidenceSignature(for rec: UnifiedRecommendation) -> String {
        "\(rec.dedupKey)|\(rec.title)|\(rec.evidence)|\(rec.priority.rawValue)"
    }

    static func loadAll(defaults: UserDefaults = .standard) -> [String: RecommendationStateRecord] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: RecommendationStateRecord].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAll(_ map: [String: RecommendationStateRecord], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    static func record(
        for rec: UnifiedRecommendation,
        defaults: UserDefaults = .standard
    ) -> RecommendationStateRecord? {
        loadAll(defaults: defaults)[rec.dedupKey]
    }

    /// يعيد الحالة الفعلية للتوصية مع مراعاة انتهاء الصلاحية وتغير الأدلة وانتهاء مدة التأجيل.
    static func lifecycleState(
        for rec: UnifiedRecommendation,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> RecommendationLifecycleState {
        guard let saved = loadAll(defaults: defaults)[rec.dedupKey] else {
            return .pending
        }
        if let validUntil = saved.validUntil, validUntil < now {
            return .pending
        }
        let currentSig = evidenceSignature(for: rec)
        switch saved.state {
        case .pending:
            return .pending
        case .accepted:
            return saved.evidenceSignature == currentSig ? .accepted : .pending
        case .dismissed:
            return saved.evidenceSignature == currentSig ? .dismissed : .pending
        case .snoozed:
            if let until = saved.snoozedUntil, until > now {
                return .snoozed
            }
            return .pending
        case .executed:
            if saved.evidenceSignature == currentSig || saved.recommendationID == rec.id {
                return .executed
            }
            return .pending
        }
    }

    /// قبول التوصية بدون تنفيذ أي إجراء تلقائي غير مصرح به وبدون XP أو ActivityEvent.
    static func accept(
        _ rec: UnifiedRecommendation,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) {
        var map = loadAll(defaults: defaults)
        map[rec.dedupKey] = RecommendationStateRecord(
            dedupKey: rec.dedupKey,
            recommendationID: rec.id,
            targetEntityID: rec.targetEntityID,
            state: .accepted,
            evidenceSignature: evidenceSignature(for: rec),
            updatedAt: now,
            validUntil: rec.validUntil,
            snoozedUntil: nil,
            executedActionID: nil
        )
        saveAll(map, defaults: defaults)
    }

    /// تجاهل التوصية مع ربط التجاهل ببصمة الأدلة حتى لا تعود فوراً دون تغير حقيقي في الأدلة.
    static func dismiss(
        _ rec: UnifiedRecommendation,
        asOf now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) {
        var map = loadAll(defaults: defaults)
        map[rec.dedupKey] = RecommendationStateRecord(
            dedupKey: rec.dedupKey,
            recommendationID: rec.id,
            targetEntityID: rec.targetEntityID,
            state: .dismissed,
            evidenceSignature: evidenceSignature(for: rec),
            updatedAt: now,
            validUntil: rec.validUntil,
            snoozedUntil: nil,
            executedActionID: nil
        )
        saveAll(map, defaults: defaults)
        let day = DayKey(date: now, calendar: calendar)
        DashboardRecommendationDismissalStore.dismiss(dedupKey: rec.dedupKey, on: day, defaults: defaults)
    }

    /// تأجيل التوصية إلى وقت لاحق دون تعديل بيانات النشاط الأصلية.
    static func snooze(
        _ rec: UnifiedRecommendation,
        option: RecommendationSnoozeOption,
        asOf now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) {
        let until = option.snoozedUntil(from: now, calendar: calendar)
        snooze(rec, until: until, asOf: now, defaults: defaults)
    }

    static func snooze(
        _ rec: UnifiedRecommendation,
        until: Date,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) {
        var map = loadAll(defaults: defaults)
        map[rec.dedupKey] = RecommendationStateRecord(
            dedupKey: rec.dedupKey,
            recommendationID: rec.id,
            targetEntityID: rec.targetEntityID,
            state: .snoozed,
            evidenceSignature: evidenceSignature(for: rec),
            updatedAt: now,
            validUntil: rec.validUntil,
            snoozedUntil: until,
            executedActionID: nil
        )
        saveAll(map, defaults: defaults)
    }

    static func markExecuted(
        _ rec: UnifiedRecommendation,
        actionID: String,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) {
        var map = loadAll(defaults: defaults)
        map[rec.dedupKey] = RecommendationStateRecord(
            dedupKey: rec.dedupKey,
            recommendationID: rec.id,
            targetEntityID: rec.targetEntityID,
            state: .executed,
            evidenceSignature: evidenceSignature(for: rec),
            updatedAt: now,
            validUntil: rec.validUntil,
            snoozedUntil: nil,
            executedActionID: actionID
        )
        saveAll(map, defaults: defaults)
    }

    static func clearState(
        forDedupKey dedupKey: String,
        defaults: UserDefaults = .standard
    ) {
        var map = loadAll(defaults: defaults)
        if map.removeValue(forKey: dedupKey) != nil {
            saveAll(map, defaults: defaults)
        }
    }

    static func isHidden(
        _ rec: UnifiedRecommendation,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> Bool {
        if let validUntil = rec.validUntil, validUntil < now {
            return true
        }
        let state = lifecycleState(for: rec, asOf: now, defaults: defaults)
        switch state {
        case .dismissed, .snoozed, .executed:
            return true
        case .pending, .accepted:
            return false
        }
    }

    static func canExecute(
        _ rec: UnifiedRecommendation,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> Bool {
        if let validUntil = rec.validUntil, validUntil < now {
            return false
        }
        return lifecycleState(for: rec, asOf: now, defaults: defaults) != .executed
    }

    /// تنظيف السجلات المنتهية الصلاحية أو المرتبطة بكيانات محذوفة/مؤرشفة.
    static func prune(
        validEntityIDs: Set<UUID>? = nil,
        asOf now: Date = .now,
        defaults: UserDefaults = .standard
    ) {
        var map = loadAll(defaults: defaults)
        let originalCount = map.count
        map = map.filter { _, record in
            if let validUntil = record.validUntil, validUntil < now {
                return false
            }
            if record.state == .snoozed, let until = record.snoozedUntil, until <= now {
                return false
            }
            if let validEntityIDs, let entityID = record.targetEntityID, !validEntityIDs.contains(entityID) {
                return false
            }
            return true
        }
        if map.count != originalCount {
            saveAll(map, defaults: defaults)
        }
    }

    static func filterVisible(
        _ recommendations: [UnifiedRecommendation],
        asOf now: Date = .now,
        validEntityIDs: Set<UUID>? = nil,
        defaults: UserDefaults = .standard
    ) -> [UnifiedRecommendation] {
        recommendations.filter { rec in
            if let validEntityIDs, let entityID = rec.targetEntityID, !validEntityIDs.contains(entityID) {
                return false
            }
            return !isHidden(rec, asOf: now, defaults: defaults)
        }
    }
}

// MARK: - وصف وتنفيذ الإجراءات عبر الخدمات الأصلية (Action Integration)

nonisolated enum RecommendationActionKind: Equatable, Sendable {
    case enableBusyDay(dayKey: DayKey)
    case scheduleTaskInPlanner(taskID: UUID, suggestedStartMinute: Int)
    case pauseGoalToReduceLoad(goalID: UUID)
    case openHabitDetails(habitID: UUID?)
    case openGoalDetails(goalID: UUID?)
    case openPlanner
    case openWeeklyReview
    case openSleep
}

nonisolated struct RecommendationActionDescriptor: Equatable, Sendable {
    let actionID: String
    let title: String
    let kind: RecommendationActionKind
    let impactSummary: String?
    let requiresConfirmation: Bool
    let isReversible: Bool
}

nonisolated enum RecommendationUndoAction: Equatable, Sendable {
    case restoreBusyDay(previousValue: String)
    case unscheduleTask(taskID: UUID, previousStartMinute: Int?)
    case restoreGoalStatus(goalID: UUID, previousStatus: GoalStatus)
}

nonisolated struct RecommendationUndoToken: Identifiable, Equatable, Sendable {
    let id = UUID()
    let dedupKey: String
    let message: String
    let undoAction: RecommendationUndoAction
}

nonisolated enum RecommendationNavigationDestination: Equatable, Sendable {
    case habits(habitID: UUID?)
    case goals(goalID: UUID?)
    case planner
    case analytics
    case sleep
}

nonisolated enum RecommendationExecutionOutcome: Equatable, Sendable {
    case executed(undoToken: RecommendationUndoToken?)
    case navigate(RecommendationNavigationDestination)
    case alreadyExecuted
    case targetUnavailable
}

@MainActor
enum RecommendationActionService {

    static func describeAction(
        for rec: UnifiedRecommendation,
        tasks: [DailyTask] = [],
        habits: [Habit] = [],
        goals: [Goal] = [],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> RecommendationActionDescriptor {
        let today = DayKey(date: now, calendar: calendar)

        if rec.id.hasPrefix("rec-overload-") {
            return RecommendationActionDescriptor(
                actionID: "enable-busy-day-\(today.rawValue)",
                title: "تفعيل وضع اليوم المزدحم",
                kind: .enableBusyDay(dayKey: today),
                impactSummary: "سيتم تفعيل وضع اليوم المزدحم لليوم وعرض النسخ المصغرة للعادات دون حذف أي بيانات أو تغيير XP.",
                requiresConfirmation: true,
                isReversible: true
            )
        }

        if rec.id.hasPrefix("rec-free-slot-"), let entityID = rec.targetEntityID,
           tasks.contains(where: { $0.id == entityID }) {
            let suggestedMinute = parseFirstTimeMinute(from: rec.evidence) ?? (9 * 60)
            let formatted = DailyPlannerEngine.formattedTime(suggestedMinute)
            return RecommendationActionDescriptor(
                actionID: "schedule-task-\(entityID.uuidString)-\(today.rawValue)",
                title: "جدولة عند \(formatted)",
                kind: .scheduleTaskInPlanner(taskID: entityID, suggestedStartMinute: suggestedMinute),
                impactSummary: "سيتم تحديد وقت المهمة في المخطط عند \(formatted) مع الحفاظ على مدتها وموعدها النهائي دون تسجيل إنجاز.",
                requiresConfirmation: true,
                isReversible: true
            )
        }

        if rec.dedupKey.hasSuffix(":reduceActiveGoalLoad"), let goalID = rec.targetEntityID,
           let goal = goals.first(where: { $0.id == goalID }) {
            return RecommendationActionDescriptor(
                actionID: "pause-goal-\(goalID.uuidString)",
                title: "إيقاف الهدف مؤقتاً",
                kind: .pauseGoalToReduceLoad(goalID: goalID),
                impactSummary: "سيتم تحويل حالة هدف «\(goal.title)» إلى «متوقف مؤقتاً» لتخفيف الضغط دون حذف بياناته أو التأثير على XP.",
                requiresConfirmation: true,
                isReversible: true
            )
        }

        switch rec.category {
        case .habit, .recovery:
            return RecommendationActionDescriptor(
                actionID: "open-habit-\(rec.targetEntityID?.uuidString ?? "all")",
                title: rec.suggestedAction ?? "مراجعة العادة",
                kind: .openHabitDetails(habitID: rec.targetEntityID),
                impactSummary: nil,
                requiresConfirmation: false,
                isReversible: false
            )
        case .goal:
            return RecommendationActionDescriptor(
                actionID: "open-goal-\(rec.targetEntityID?.uuidString ?? "all")",
                title: rec.suggestedAction ?? "مراجعة الهدف",
                kind: .openGoalDetails(goalID: rec.targetEntityID),
                impactSummary: nil,
                requiresConfirmation: false,
                isReversible: false
            )
        case .planning, .workload:
            return RecommendationActionDescriptor(
                actionID: "open-planner",
                title: "فتح المخطط اليومي",
                kind: .openPlanner,
                impactSummary: nil,
                requiresConfirmation: false,
                isReversible: false
            )
        case .review:
            return RecommendationActionDescriptor(
                actionID: "open-weekly-review",
                title: "فتح المراجعة الأسبوعية",
                kind: .openWeeklyReview,
                impactSummary: nil,
                requiresConfirmation: false,
                isReversible: false
            )
        case .sleep:
            return RecommendationActionDescriptor(
                actionID: "open-sleep",
                title: "فتح سجل النوم",
                kind: .openSleep,
                impactSummary: nil,
                requiresConfirmation: false,
                isReversible: false
            )
        }
    }

    @discardableResult
    static func execute(
        _ rec: UnifiedRecommendation,
        tasks: [DailyTask] = [],
        habits: [Habit] = [],
        goals: [Goal] = [],
        context: ModelContext? = nil,
        defaults: UserDefaults = .standard,
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> RecommendationExecutionOutcome {
        let descriptor = describeAction(for: rec, tasks: tasks, habits: habits, goals: goals, now: now, calendar: calendar)

        if descriptor.requiresConfirmation {
            guard RecommendationStateStore.canExecute(rec, asOf: now, defaults: defaults) else {
                return .alreadyExecuted
            }
        }

        switch descriptor.kind {
        case .enableBusyDay(let dayKey):
            let previous = defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? ""
            defaults.set(dayKey.rawValue, forKey: AppSettingsKeys.busyDayKey)
            RecommendationStateStore.markExecuted(rec, actionID: descriptor.actionID, asOf: now, defaults: defaults)
            return .executed(
                undoToken: RecommendationUndoToken(
                    dedupKey: rec.dedupKey,
                    message: "تم تفعيل وضع اليوم المزدحم",
                    undoAction: .restoreBusyDay(previousValue: previous)
                )
            )

        case .scheduleTaskInPlanner(let taskID, let startMinute):
            guard tasks.contains(where: { $0.id == taskID }) else {
                return .targetUnavailable
            }
            let previousStart = TaskPlanMetaStore.load(for: taskID, defaults: defaults).reminderMinutes
            PlannerScheduleService.rescheduleTask(taskID, toStartMinute: startMinute, defaults: defaults)
            RecommendationStateStore.markExecuted(rec, actionID: descriptor.actionID, asOf: now, defaults: defaults)
            return .executed(
                undoToken: RecommendationUndoToken(
                    dedupKey: rec.dedupKey,
                    message: "تمت جدولة المهمة في المخطط",
                    undoAction: .unscheduleTask(taskID: taskID, previousStartMinute: previousStart)
                )
            )

        case .pauseGoalToReduceLoad(let goalID):
            guard let goal = goals.first(where: { $0.id == goalID }), let context else {
                return .targetUnavailable
            }
            let previousStatus = goal.status
            _ = ActivityProgressEngine.setGoalStatus(goal, to: .paused, in: context, defaults: defaults, now: now)
            try? context.save()
            RecommendationStateStore.markExecuted(rec, actionID: descriptor.actionID, asOf: now, defaults: defaults)
            return .executed(
                undoToken: RecommendationUndoToken(
                    dedupKey: rec.dedupKey,
                    message: "تم إيقاف الهدف مؤقتاً",
                    undoAction: .restoreGoalStatus(goalID: goalID, previousStatus: previousStatus)
                )
            )

        case .openHabitDetails(let habitID):
            return .navigate(.habits(habitID: habitID))
        case .openGoalDetails(let goalID):
            return .navigate(.goals(goalID: goalID))
        case .openPlanner:
            return .navigate(.planner)
        case .openWeeklyReview:
            return .navigate(.analytics)
        case .openSleep:
            return .navigate(.sleep)
        }
    }

    static func undo(
        _ token: RecommendationUndoToken,
        goals: [Goal] = [],
        context: ModelContext? = nil,
        defaults: UserDefaults = .standard
    ) {
        switch token.undoAction {
        case .restoreBusyDay(let previousValue):
            defaults.set(previousValue, forKey: AppSettingsKeys.busyDayKey)
        case .unscheduleTask(let taskID, let previousStartMinute):
            if let previousStartMinute {
                PlannerScheduleService.rescheduleTask(taskID, toStartMinute: previousStartMinute, defaults: defaults)
            } else {
                PlannerScheduleService.unscheduleTask(taskID, defaults: defaults)
            }
        case .restoreGoalStatus(let goalID, let previousStatus):
            if let goal = goals.first(where: { $0.id == goalID }), let context {
                _ = ActivityProgressEngine.setGoalStatus(goal, to: previousStatus, in: context, defaults: defaults)
                try? context.save()
            }
        }
        RecommendationStateStore.clearState(forDedupKey: token.dedupKey, defaults: defaults)
    }

    /// استخراج أول وقت بصيغة HH:mm من نص الدليل إن وُجد (مثل 09:00 أو 9:00).
    private static func parseFirstTimeMinute(from text: String) -> Int? {
        let pattern = #"(\d{1,2}):(\d{2})"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges == 3,
              let hRange = Range(match.range(at: 1), in: text),
              let mRange = Range(match.range(at: 2), in: text),
              let hour = Int(text[hRange]),
              let minute = Int(text[mRange]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return hour * 60 + minute
    }
}
