import Foundation

// MARK: - النماذج الحالية المتوافقة رجعياً مع DailyPlannerView وPhase4PlannerTests

/// نوع الكتلة الزمنية في المخطط اليومي.
nonisolated enum PlannerBlockKind: String, Codable, Equatable, Sendable {
    case task
    case habit

    var title: String {
        switch self {
        case .task: return "مهمة"
        case .habit: return "عادة"
        }
    }
}

/// كتلة زمنية مجدولة في يوم محدد.
nonisolated struct PlannerTimeBlock: Identifiable, Equatable, Sendable {
    let id: String
    let entityID: UUID
    let kind: PlannerBlockKind
    let title: String
    let subtitle: String?
    let startMinute: Int
    let durationMinutes: Int
    let isDone: Bool
    let isOverdue: Bool
    let icon: String

    var endMinute: Int {
        min(1440, startMinute + max(15, durationMinutes))
    }
}

/// عنصر مستحق اليوم لم يُحدد له وقت بعد.
nonisolated struct UnscheduledPlannerItem: Identifiable, Equatable, Sendable {
    let id: String
    let entityID: UUID
    let kind: PlannerBlockKind
    let title: String
    let isDone: Bool
    let isOverdue: Bool
    let estimatedMinutes: Int
    let icon: String
}

/// تعارض زمني بين كتلتين متداخلتين في نفس اليوم.
nonisolated struct PlannerConflict: Identifiable, Equatable, Sendable {
    let id: String
    let firstTitle: String
    let secondTitle: String
    let overlapMinutes: Int
    let startMinute: Int
    let endMinute: Int
}

/// ملخص خطة يوم واحد في المخطط اليومي.
nonisolated struct DayPlanSummary: Equatable, Sendable {
    let dayKey: DayKey
    let blocks: [PlannerTimeBlock]
    let unscheduled: [UnscheduledPlannerItem]
    let conflicts: [PlannerConflict]
    let plannedMinutes: Int
    let completedMinutes: Int
    let isBusyDay: Bool
}

/// ملخص يوم واحد داخل التقويم الموحد متعدد المجالات.
nonisolated struct DayCalendarSummary: Identifiable, Equatable, Sendable {
    var id: String { dayKey.rawValue }
    let dayKey: DayKey
    let dayNumber: Int
    let tasksDone: Int
    let tasksTotal: Int
    let habitsDone: Int
    let habitsTotal: Int
    let obligationsDue: Int
    let obligationsPaid: Int
    let sleepMinutes: Int?

    var hasAnyActivity: Bool {
        tasksTotal > 0 || habitsTotal > 0 || obligationsDue > 0 || (sleepMinutes ?? 0) > 0
    }
}

// MARK: - المرحلة 1D: نماذج التخطيط اليومي الذكي (Phase 1D Daily Planner Models)

/// نوع مصدر العنصر داخل الخطة اليومية المنسّقة.
nonisolated enum PlannedItemSourceType: String, Codable, Equatable, Sendable {
    case task
    case habit
    case routine
    case focusBlock
    case reading
    case learning
    case personalActivity
    case recovery
    case other

    var title: String {
        switch self {
        case .task: return "مهمة"
        case .habit: return "عادة"
        case .routine: return "روتين"
        case .focusBlock: return "جلسة تركيز"
        case .reading: return "قراءة"
        case .learning: return "تعلّم"
        case .personalActivity: return "نشاط شخصي"
        case .recovery: return "تعافٍ وراحة"
        case .other: return "نشاط آخر"
        }
    }
}

/// حالة تنفيذ العنصر داخل الخطة (فصل صارم بين المخطط والمنفذ والمؤجل والمتخطى).
nonisolated enum PlannedCompletionStatus: String, Codable, Equatable, Sendable {
    case planned
    case completed
    case skipped
    case deferred
    case paused

    var title: String {
        switch self {
        case .planned: return "مخطط"
        case .completed: return "منفذ"
        case .skipped: return "متخطى"
        case .deferred: return "مؤجل"
        case .paused: return "متوقف مؤقتاً"
        }
    }
}

/// الحالة العامة لخطة اليوم.
nonisolated enum DailyPlanningStatus: String, Codable, Equatable, Sendable {
    case empty
    case balanced
    case heavy
    case overloaded
    case disrupted
    case completed

    var title: String {
        switch self {
        case .empty: return "يوم مفتوح"
        case .balanced: return "خطة متوازنة"
        case .heavy: return "خطة مزدحمة"
        case .overloaded: return "حمل زائد"
        case .disrupted: return "يوم متغير يحتاج إعادة ترتيب"
        case .completed: return "مكتمل"
        }
    }
}

/// مستوى الحمل اليومي والمعرفي.
nonisolated enum DailyWorkloadLevel: String, Codable, Equatable, Sendable {
    case light
    case balanced
    case heavy
    case overloaded
    case insufficientData

    var title: String {
        switch self {
        case .light: return "خفيف"
        case .balanced: return "متوازن"
        case .heavy: return "مرتفع"
        case .overloaded: return "مفرط الحمل"
        case .insufficientData: return "بيانات غير كافية"
        }
    }
}

/// تفضيلات التخطيط اليومي (إعادة استخدام الإعدادات الحالية مع قيم افتراضية مرنة لا تجبر المستخدم).
nonisolated struct PlanningPreferences: Codable, Equatable, Sendable {
    var dayStartMinute: Int = 6 * 60
    var dayEndMinute: Int = 22 * 60
    var workStartMinute: Int? = nil
    var workEndMinute: Int? = nil
    var preferredFocusWindows: [HabitTimeWindow] = [.morning]
    var breakMinutesBetweenBlocks: Int = 10
    var maxContinuousFocusMinutes: Int = 90
    /// نسبة الوقت الاحتياطي غير المحجوز (افتراضياً 20% لتفادي حشو اليوم 100%).
    var bufferRatio: Double = 0.20
    /// الحد الأقصى للأهداف المبرزة في اليوم الواحد لتفادي تشتت الأولويات.
    var maxDailyHighlightedGoals: Int = 2
    var respectQuietHours: Bool = true

    static let `default` = PlanningPreferences()
}

/// مخزن خفيف لتفضيلات التخطيط اليومي دون تعديل `AppSchema`.
nonisolated enum PlanningPreferencesStore {
    static let storageKey = "personalos.planner.preferences.v1"

    static func load(defaults: UserDefaults = .standard) -> PlanningPreferences {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(PlanningPreferences.self, from: data) else {
            return .default
        }
        return decoded
    }

    static func save(_ prefs: PlanningPreferences, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(prefs) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

/// عنصر داخل الخطة اليومية يحافظ على مرجع الكيان الأصلي (`itemID`) دون إنشاء نسخة موازية.
nonisolated struct PlannedItem: Identifiable, Equatable, Sendable {
    let id: String
    let itemID: UUID
    let sourceType: PlannedItemSourceType
    let title: String
    let scheduledStartMinute: Int?
    let scheduledEndMinute: Int?
    /// `nil` عندما لا تكون المدة معروفة — لا نخترع مدة دقيقة غير موجودة.
    let estimatedDurationMinutes: Int?
    let isDurationEstimated: Bool
    let isFixedCommitment: Bool
    let priorityScore: Double
    let priorityLevel: TaskPriority
    let ordering: Int
    let completionStatus: PlannedCompletionStatus
    let isOverdue: Bool
    let isPaused: Bool
    let isRestDay: Bool
    let isBlocked: Bool
    let isPinnedPriority: Bool
    let isRecoverySuggested: Bool
    let minimumVersionText: String?
    let goalIDs: [UUID]
    let notes: String?
    /// صياغة نية تنفيذية (Implementation Intention) عند توفر محفز أو سياق فعلي.
    let implementationIntention: String?
}

/// فترة زمنية مخططة في اليوم (مرتبطة اختيارياً بمهمة أو عادة أو روتين أو تركيز).
nonisolated struct PlanningTimeBlock: Identifiable, Equatable, Sendable {
    let id: String
    let itemID: UUID
    let sourceType: PlannedItemSourceType
    let title: String
    let startMinute: Int
    let endMinute: Int
    let durationMinutes: Int
    let isFixedCommitment: Bool
    let isReschedulable: Bool
    let isCompleted: Bool
    let goalIDs: [UUID]
}

/// تفصيل الوقت المتاح والاحتياطي والنوم في اليوم.
nonisolated struct AvailableTimeBreakdown: Equatable, Sendable {
    let dayStartMinute: Int
    let dayEndMinute: Int
    let currentEffectiveMinute: Int
    let totalDaySpanMinutes: Int
    let sleepAndQuietMinutes: Int
    let fixedCommittedMinutes: Int
    let rawAvailableMinutes: Int
    let reservedBufferMinutes: Int
    let usableCapacityMinutes: Int
    let remainingOpenMinutes: Int
    let freeWindows: [TimeWindowSlot]
}

/// نافذة زمنية فارغة صالحة للجدولة أو التركيز.
nonisolated struct TimeWindowSlot: Equatable, Sendable {
    let startMinute: Int
    let endMinute: Int

    var durationMinutes: Int {
        max(0, endMinute - startMinute)
    }
}

/// تقييم الحمل اليومي والمعرفي.
nonisolated struct DailyWorkloadAssessment: Equatable, Sendable {
    let level: DailyWorkloadLevel
    let plannedKnownMinutes: Int
    let fixedCommitmentMinutes: Int
    let availableMinutes: Int
    let reservedBufferMinutes: Int
    let usableCapacityMinutes: Int
    let focusMinutesPlanned: Int
    let unknownDurationItemCount: Int
    let contextSwitchCount: Int
    let hasSufficientDurationData: Bool
    let isHeuristicEstimate: Bool
    let summaryText: String
}

/// ملخص إكمال اليوم (يفصل المخطط عن المنفذ والمؤجل).
nonisolated struct DailyCompletionSummary: Equatable, Sendable {
    let totalPlannedItems: Int
    let completedCount: Int
    let plannedOpenCount: Int
    let skippedCount: Int
    let deferredCount: Int
    let completedKnownMinutes: Int
    let remainingKnownMinutes: Int
}

/// تحليل العناصر غير المنجزة في اليوم.
nonisolated struct UnfinishedItemsAnalysis: Equatable, Sendable {
    let overdueTaskIDs: [UUID]
    let unscheduledTaskIDs: [UUID]
    let pendingHabitIDs: [UUID]
    let recoveryHabitIDs: [UUID]
    let incompleteRoutineIDs: [UUID]
    let blockedTaskIDs: [UUID]
    let totalOpenCount: Int
}

/// اقتراح الخطوة التالية الأكثر فائدة مع تفسير السبب والأدلة.
nonisolated struct DailyNextBestAction: Equatable, Sendable {
    let itemID: UUID?
    let sourceType: PlannedItemSourceType?
    let title: String
    let reason: String
    let supportingEvidence: [String]
    let suggestedDurationMinutes: Int?
    let implementationIntention: String?
    let isHeuristicEstimate: Bool
}

/// اقتراح إعادة جدولة لعنصر دون تعديل بياناته تلقائياً.
nonisolated struct RescheduleSuggestion: Identifiable, Equatable, Sendable {
    let id: String
    let itemID: UUID
    let sourceType: PlannedItemSourceType
    let title: String
    let suggestedDay: DayKey
    let suggestedStartMinute: Int?
    let suggestedEndMinute: Int?
    let reason: String
    let isDeferredToFutureDay: Bool
    let isOptionalRecommendation: Bool
}

/// مقترح إعادة توازن اليوم عند التعطل أو التأخر أو انتهاء مهمة مبكراً.
nonisolated struct RebalanceProposal: Equatable, Sendable {
    enum DisruptionTrigger: String, Equatable, Sendable {
        case taskFinishedEarly
        case activityDelayed
        case activityMissed
        case urgentTaskAdded
        case availableTimeReduced
        case itemCancelled
        case focusSessionAdded
    }

    let trigger: DisruptionTrigger
    let replannedFromMinute: Int
    let keepTodayItems: [PlannedItem]
    let rescheduleSuggestions: [RescheduleSuggestion]
    let protectedQuietAndSleep: Bool
    let summaryText: String
    let isAutomaticMutation: Bool
}

/// توصية تخطيط يومي قابلة للتفسير (غير ملزمة ولا تُطبّق تلقائياً).
nonisolated struct DailyPlanningRecommendation: Identifiable, Equatable, Sendable {
    enum Priority: String, Equatable, Sendable {
        case primary
        case secondary
    }

    enum Confidence: String, Equatable, Sendable {
        case high
        case medium
        case low
    }

    let id: String
    let title: String
    let reason: String
    let supportingEvidence: String
    let suggestedAction: String
    let priority: Priority
    let confidence: Confidence
    let isHeuristicEstimate: Bool
    let isOptionalRecommendation: Bool
}

/// نموذج الخطة اليومية المتكاملة (Phase 1D).
nonisolated struct DailyPlan: Identifiable, Equatable, Sendable {
    let id: String
    let dayKey: DayKey
    let plannedItems: [PlannedItem]
    let timeBlocks: [PlanningTimeBlock]
    let unscheduledItems: [PlannedItem]
    let conflicts: [PlannerConflict]
    let availableTime: AvailableTimeBreakdown
    let plannedFocusDurationMinutes: Int
    let workload: DailyWorkloadAssessment
    let completionSummary: DailyCompletionSummary
    let planningStatus: DailyPlanningStatus
    let highlightedGoalIDs: [UUID]
    let isBusyDay: Bool
    let createdAt: Date
    let updatedAt: Date
}

/// تقرير تحليل اليوم الكامل (يجمع الخطة + العناصر المفتوحة + الخطوة التالية + التوصيات).
nonisolated struct DayAnalysisReport: Equatable, Sendable {
    let plan: DailyPlan
    let unfinished: UnfinishedItemsAnalysis
    let nextBestAction: DailyNextBestAction
    let recommendations: [DailyPlanningRecommendation]
    let hasSufficientData: Bool
    let isHeuristicEstimate: Bool
}

// MARK: - محرك التخطيط اليومي الذكي

/// محرك التخطيط اليومي والتقويم الموحد — يبني الجداول الزمنية، يحلل الحمل اليومي،
/// ينسّق العادات والأهداف والمهام والروتين والتركيز، ويقترح إعادة التخطيط دون تعديل تلقائي للكيانات.
enum DailyPlannerEngine {

    static let defaultTaskDurationMinutes = 30
    static let defaultHabitDurationMinutes = 30
    static let maxRecommendations = 3

    // MARK: - الواجهات المتوافقة رجعياً (Phase 4 & DailyPlannerView)

    /// يبني خطة اليوم الزمنية المتوافقة مع `DailyPlannerView` و`Phase4PlannerTests`.
    @MainActor
    static func buildDayPlan(
        for day: DayKey,
        tasks: [DailyTask],
        habits: [Habit],
        defaults: UserDefaults = .standard,
        calendar: Calendar = .gregorian()
    ) -> DayPlanSummary {
        let dayDate = day.date(in: calendar.timeZone)
        let today = DayKey.today(calendar: calendar)
        let isToday = day == today
        let busyKey = defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? ""
        let isBusyDay = isToday && busyKey == today.rawValue

        var blocks: [PlannerTimeBlock] = []
        var unscheduled: [UnscheduledPlannerItem] = []

        // 1. المهام المستحقة في هذا اليوم (وتشمل المتأخرة إذا كنا نعرض اليوم الحالي)
        let dayTasks = tasks.filter { task in
            calendar.isDate(task.day, inSameDayAs: dayDate) || (isToday && task.isOverdue(asOf: dayDate, calendar: calendar))
        }

        for task in dayTasks {
            let meta = TaskPlanMetaStore.load(for: task.id, defaults: defaults)
            let duration = clampDuration(meta.estimatedMinutes ?? defaultTaskDurationMinutes)
            let overdue = task.isOverdue(asOf: dayDate, calendar: calendar)

            if let start = meta.reminderMinutes, (0..<1440).contains(start) {
                blocks.append(
                    PlannerTimeBlock(
                        id: "task-\(task.id.uuidString)",
                        entityID: task.id,
                        kind: .task,
                        title: task.title,
                        subtitle: overdue ? "متأخرة" : nil,
                        startMinute: start,
                        durationMinutes: duration,
                        isDone: task.isDone,
                        isOverdue: overdue,
                        icon: "checklist"
                    )
                )
            } else {
                unscheduled.append(
                    UnscheduledPlannerItem(
                        id: "task-\(task.id.uuidString)",
                        entityID: task.id,
                        kind: .task,
                        title: task.title,
                        isDone: task.isDone,
                        isOverdue: overdue,
                        estimatedMinutes: duration,
                        icon: "checklist"
                    )
                )
            }
        }

        // 2. العادات المجدولة في هذا اليوم (مع احترام الأيام المرنة وأيام الراحة والتوقف)
        let dayHabits = habits.filter { habit in
            !HabitManagementPersistence.isArchived(habit.id, defaults: defaults)
                && habit.existed(on: day)
                && !habit.isPaused(on: day)
                && isHabitEligibleForDayPlan(habit, on: day, calendar: calendar, defaults: defaults)
        }

        for habit in dayHabits {
            let done = habit.isCompleted(on: day)
            let displayTitle = isBusyDay ? habit.minimumText : habit.name

            if let start = habit.reminderMinutes, (0..<1440).contains(start) {
                blocks.append(
                    PlannerTimeBlock(
                        id: "habit-\(habit.id.uuidString)",
                        entityID: habit.id,
                        kind: .habit,
                        title: displayTitle,
                        subtitle: isBusyDay && !habit.minimumVersion.isEmpty ? "مصغّرة" : nil,
                        startMinute: start,
                        durationMinutes: defaultHabitDurationMinutes,
                        isDone: done,
                        isOverdue: false,
                        icon: habit.icon
                    )
                )
            } else {
                unscheduled.append(
                    UnscheduledPlannerItem(
                        id: "habit-\(habit.id.uuidString)",
                        entityID: habit.id,
                        kind: .habit,
                        title: displayTitle,
                        isDone: done,
                        isOverdue: false,
                        estimatedMinutes: defaultHabitDurationMinutes,
                        icon: habit.icon
                    )
                )
            }
        }

        blocks.sort {
            if $0.startMinute != $1.startMinute { return $0.startMinute < $1.startMinute }
            if $0.isDone != $1.isDone { return !$0.isDone }
            return $0.title < $1.title
        }

        unscheduled.sort {
            if $0.isDone != $1.isDone { return !$0.isDone }
            if $0.isOverdue != $1.isOverdue { return $0.isOverdue }
            return $0.title < $1.title
        }

        let conflicts = detectConflicts(in: blocks)
        let plannedMinutes = blocks.reduce(0) { $0 + $1.durationMinutes }
        let completedMinutes = blocks.filter(\.isDone).reduce(0) { $0 + $1.durationMinutes }

        return DayPlanSummary(
            dayKey: day,
            blocks: blocks,
            unscheduled: unscheduled,
            conflicts: conflicts,
            plannedMinutes: plannedMinutes,
            completedMinutes: completedMinutes,
            isBusyDay: isBusyDay
        )
    }

    /// يكتشف التداخلات الزمنية بين الكتل المرتبة زمنياً.
    static func detectConflicts(in sortedBlocks: [PlannerTimeBlock]) -> [PlannerConflict] {
        guard sortedBlocks.count >= 2 else { return [] }
        let sorted = sortedBlocks.sorted { $0.startMinute < $1.startMinute }
        var conflicts: [PlannerConflict] = []

        for i in 0..<(sorted.count - 1) {
            let current = sorted[i]
            for j in (i + 1)..<sorted.count {
                let next = sorted[j]
                if next.startMinute < current.endMinute {
                    let overlapEnd = min(current.endMinute, next.endMinute)
                    let overlap = overlapEnd - next.startMinute
                    if overlap > 0 {
                        conflicts.append(
                            PlannerConflict(
                                id: "\(current.id)::\(next.id)",
                                firstTitle: current.title,
                                secondTitle: next.title,
                                overlapMinutes: overlap,
                                startMinute: next.startMinute,
                                endMinute: overlapEnd
                            )
                        )
                    }
                } else {
                    break
                }
            }
        }

        return conflicts
    }

    /// يبني ملخصاً شهرياً للتقويم الموحد يجمع المهام والعادات والالتزامات المالية وسجل النوم.
    @MainActor
    static func buildMonthCalendar(
        for monthDate: Date,
        tasks: [DailyTask],
        habits: [Habit],
        obligations: [FinanceObligation],
        sleepLogs: [SleepLog],
        defaults: UserDefaults = .standard,
        calendar: Calendar = .gregorian()
    ) -> [DayCalendarSummary] {
        let comps = calendar.dateComponents([.year, .month], from: monthDate)
        guard let monthStart = calendar.date(from: comps),
              let dayRange = calendar.range(of: .day, in: .month, for: monthStart) else {
            return []
        }

        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        let sleepByDayKey = Dictionary(
            sleepLogs.map { ($0.dayKey, $0.durationMinutes) },
            uniquingKeysWith: { first, _ in first }
        )

        return dayRange.map { dayNum in
            let date = calendar.date(byAdding: .day, value: dayNum - 1, to: monthStart) ?? monthStart
            let key = DayKey(date: date, timeZone: calendar.timeZone)

            let dayTasks = tasks.filter { calendar.isDate($0.day, inSameDayAs: date) }
            let tasksDone = dayTasks.filter(\.isDone).count

            let scheduledHabits = activeHabits.filter {
                $0.existed(on: key) && $0.isScheduled(on: key) && !$0.isPaused(on: key)
            }
            let habitsDone = scheduledHabits.filter { $0.isCompleted(on: key) }.count

            let dayObligations = obligations.filter { calendar.isDate($0.dueDate, inSameDayAs: date) }
            let obligationsPaid = dayObligations.filter(\.isPaid).count

            return DayCalendarSummary(
                dayKey: key,
                dayNumber: dayNum,
                tasksDone: tasksDone,
                tasksTotal: dayTasks.count,
                habitsDone: habitsDone,
                habitsTotal: scheduledHabits.count,
                obligationsDue: dayObligations.count,
                obligationsPaid: obligationsPaid,
                sleepMinutes: sleepByDayKey[key.rawValue]
            )
        }
    }

    /// يجدول مهمة في وقت ومدة محددين عبر `TaskPlanMetaStore`.
    static func scheduleTask(
        _ taskID: UUID,
        startMinute: Int,
        durationMinutes: Int,
        defaults: UserDefaults = .standard
    ) {
        let clampedStart = min(max(startMinute, 0), 1425)
        let clampedDuration = clampDuration(durationMinutes)
        let meta = TaskPlanMetaStore.Meta(
            reminderMinutes: clampedStart,
            estimatedMinutes: clampedDuration
        )
        TaskPlanMetaStore.save(meta, for: taskID, defaults: defaults)
    }

    /// يزيل جدولة الوقت عن مهمة مع الإبقاء على مدتها التقديرية.
    static func unscheduleTask(
        _ taskID: UUID,
        defaults: UserDefaults = .standard
    ) {
        var meta = TaskPlanMetaStore.load(for: taskID, defaults: defaults)
        meta.reminderMinutes = nil
        TaskPlanMetaStore.save(meta, for: taskID, defaults: defaults)
    }

    /// يعيد جدولة وقت مهمة مع الحفاظ التام على مدتها الحالية دون اختراع مدة غير موجودة.
    static func rescheduleTaskPreservingDuration(
        _ taskID: UUID,
        startMinute: Int,
        defaults: UserDefaults = .standard
    ) {
        let clampedStart = min(max(startMinute, 0), 1425)
        var meta = TaskPlanMetaStore.load(for: taskID, defaults: defaults)
        meta.reminderMinutes = clampedStart
        TaskPlanMetaStore.save(meta, for: taskID, defaults: defaults)
    }

    static func clampDuration(_ minutes: Int) -> Int {
        min(max(minutes, 15), 480)
    }

    static func formattedDuration(_ minutes: Int) -> String {
        let safe = max(0, minutes)
        let hours = safe / 60
        let rem = safe % 60
        if hours == 0 { return "\(rem) د" }
        if rem == 0 { return "\(hours) س" }
        return "\(hours) س \(rem) د"
    }

    static func formattedTime(_ minutes: Int, locale: Locale = AppLocale.arabic) -> String {
        let clamped = min(max(minutes, 0), 1439)
        let calendar = Calendar.gregorian()
        let date = calendar.date(bySettingHour: clamped / 60, minute: clamped % 60, second: 0, of: .now) ?? .now
        return date.formatted(.dateTime.hour().minute().locale(locale))
    }

    // MARK: - المرحلة 1D: محرك التخطيط اليومي الذكي (Build / Analyze / Schedule / Rebalance)

    /// يبني خطة يومية منسّقة وحتمية للقراءة فقط من البيانات الحالية دون تعديل أي سجل أو XP أو Streak.
    @MainActor
    static func buildPlan(
        for day: DayKey,
        tasks: [DailyTask] = [],
        habits: [Habit] = [],
        goals: [Goal] = [],
        links: [GoalTaskLink] = [],
        routines: [Routine]? = nil,
        routineLogs: [String: RoutineDayLog]? = nil,
        focusSessions: [FocusSessionRecord]? = nil,
        sleepLogs: [SleepLog] = [],
        taskPriorities: [UUID: TaskPriority] = [:],
        preferences: PlanningPreferences? = nil,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> DailyPlan {
        let prefs = preferences ?? PlanningPreferencesStore.load(defaults: defaults)
        let dayDate = day.date(in: calendar.timeZone)
        let today = DayKey(date: now, calendar: calendar)
        let isToday = day == today
        let busyKey = defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? ""
        let isBusyDay = isToday && busyKey == today.rawValue

        let routineState = GoalRoutinePersistence.load(defaults: defaults)
        let resolvedRoutines = routines ?? routineState.routines.filter { !$0.isTemplate }
        let resolvedRoutineLogs = routineLogs ?? routineState.routineLogs
        let resolvedFocus = focusSessions ?? WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
        let pinsData = defaults.data(forKey: DailyPriorityStore.storageKey) ?? Data()
        let pins = DailyPriorityStore.decode(pinsData)

        // 1. تقييم العادات والتعافي في تمريرة واحدة، ثم تحليل الأهداف (Phase 3C/3F)
        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        let habitSnapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: activeHabits,
            today: day,
            calendar: calendar,
            defaults: defaults,
            now: now
        )

        let activeGoals = goals.filter { !$0.isArchived && !$0.isPaused && !$0.isCompleted }
        var goalReportsByID: [UUID: GoalIntelligenceEngine.GoalIntelligenceReport] = [:]
        for goal in activeGoals {
            goalReportsByID[goal.id] = GoalIntelligenceEngine.analyze(
                goal: goal,
                allGoals: goals,
                tasks: tasks,
                links: links,
                habits: habits,
                habitSnapshots: habitSnapshots,
                now: now,
                calendar: calendar,
                defaults: defaults
            )
        }
        let highlightedGoals = activeGoals
            .sorted { lhs, rhs in
                let r1 = goalReportsByID[lhs.id]
                let r2 = goalReportsByID[rhs.id]
                let s1 = goalAttentionRank(r1?.state ?? .insufficientData)
                let s2 = goalAttentionRank(r2?.state ?? .insufficientData)
                if s1 != s2 { return s1 > s2 }
                return lhs.createdAt < rhs.createdAt
            }
            .prefix(max(1, prefs.maxDailyHighlightedGoals))
            .map(\.id)

        // 2. المهام المستحقة اليوم (أو المتأخرة لليوم الحالي)
        var rawItems: [PlannedItem] = []
        let dayTasks = tasks.filter { task in
            calendar.isDate(task.day, inSameDayAs: dayDate) || (isToday && task.isOverdue(asOf: dayDate, calendar: calendar))
        }
        for task in dayTasks {
            let meta = TaskPlanMetaStore.load(for: task.id, defaults: defaults)
            let priority = taskPriorities[task.id] ?? .none
            let overdue = task.isOverdue(asOf: dayDate, calendar: calendar)
            let blocked = TaskIntelligenceEngine.isBlocked(task.id, in: tasks, defaults: defaults)
            let goalIDs = DomainRelationshipService.affectedGoalIDs(forTaskID: task.id, links: links)
            let isPinned = pins.taskIDs.contains(task.id)

            let knownDuration = meta.estimatedMinutes.map(clampDuration)
            let scheduledStart: Int? = meta.reminderMinutes.flatMap { (0..<1440).contains($0) ? $0 : nil }
            let scheduledEnd: Int? = scheduledStart.map { min(1440, $0 + (knownDuration ?? defaultTaskDurationMinutes)) }

            let score = computeTaskPriorityScore(
                task: task,
                priority: priority,
                isOverdue: overdue,
                isPinned: isPinned,
                isBlocked: blocked,
                goalIDs: goalIDs,
                goalReports: goalReportsByID
            )

            let status: PlannedCompletionStatus = task.isDone ? .completed : .planned

            rawItems.append(
                PlannedItem(
                    id: "task-\(task.id.uuidString)",
                    itemID: task.id,
                    sourceType: .task,
                    title: task.title,
                    scheduledStartMinute: scheduledStart,
                    scheduledEndMinute: scheduledEnd,
                    estimatedDurationMinutes: knownDuration,
                    isDurationEstimated: knownDuration != nil,
                    isFixedCommitment: scheduledStart != nil,
                    priorityScore: score,
                    priorityLevel: priority,
                    ordering: 0,
                    completionStatus: status,
                    isOverdue: overdue,
                    isPaused: false,
                    isRestDay: false,
                    isBlocked: blocked,
                    isPinnedPriority: isPinned,
                    isRecoverySuggested: false,
                    minimumVersionText: nil,
                    goalIDs: goalIDs,
                    notes: overdue ? "متأخرة" : (blocked ? "معلّقة على مهمة سابقة" : nil),
                    implementationIntention: nil
                )
            )
        }

        // 3. العادات المجدولة (مع استبعاد الأيام المتوقفة وأيام الراحة والأسبوعية المرنة المكتملة عبر HabitRecoveryCoordinator)
        for habit in activeHabits {
            guard habit.existed(on: day) else { continue }
            guard !habit.isPaused(on: day) else { continue }
            let snap = habitSnapshots[habit.id] ?? HabitRecoveryCoordinator.evaluate(
                habit: habit,
                allHabits: activeHabits,
                today: day,
                calendar: calendar,
                defaults: defaults,
                now: now
            )
            guard isHabitEligibleForDayPlan(habit, on: day, snapshot: snap, calendar: calendar, defaults: defaults) else { continue }

            let smart = snap.smartReport
            let recovery = snap.recoveryReport
            let done = habit.isCompleted(on: day)
            let isInRecovery = snap.state == .atRisk || snap.state == .missed || snap.state == .recoverySuggested || snap.state == .recovering
            let useMinimum = isBusyDay || isInRecovery
            let minText = habit.minimumVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : habit.minimumVersion
            let displayTitle = (useMinimum && minText != nil) ? habit.minimumText : habit.name

            let goalIDs = DomainRelationshipService.affectedGoalIDs(forHabitID: habit.id, defaults: defaults)
            let isPinned = pins.habitIDs.contains(habit.id)
            let scheduledStart: Int? = habit.reminderMinutes.flatMap { (0..<1440).contains($0) ? $0 : nil }
            let duration = defaultHabitDurationMinutes
            let scheduledEnd: Int? = scheduledStart.map { min(1440, $0 + duration) }

            let intention: String? = {
                let cue = habit.cue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cue.isEmpty else { return nil }
                return "عند \(cue): \(displayTitle)"
            }()

            let score = computeHabitPriorityScore(
                smart: smart,
                recovery: recovery,
                isPinned: isPinned,
                goalIDs: goalIDs,
                goalReports: goalReportsByID
            )

            rawItems.append(
                PlannedItem(
                    id: "habit-\(habit.id.uuidString)",
                    itemID: habit.id,
                    sourceType: .habit,
                    title: displayTitle,
                    scheduledStartMinute: scheduledStart,
                    scheduledEndMinute: scheduledEnd,
                    estimatedDurationMinutes: duration,
                    isDurationEstimated: true,
                    isFixedCommitment: scheduledStart != nil,
                    priorityScore: score,
                    priorityLevel: isPinned ? .high : .medium,
                    ordering: 0,
                    completionStatus: done ? .completed : .planned,
                    isOverdue: false,
                    isPaused: false,
                    isRestDay: false,
                    isBlocked: false,
                    isPinnedPriority: isPinned,
                    isRecoverySuggested: isInRecovery,
                    minimumVersionText: minText,
                    goalIDs: goalIDs,
                    notes: isInRecovery ? "نسخة تعافٍ مصغّرة" : nil,
                    implementationIntention: intention
                )
            )
        }

        // 4. الروتينات المجدولة لليوم (دون تكرار خطوات مرتبطة بعادات في سجل الإنجاز)
        for routine in resolvedRoutines where !routine.isTemplate && routine.isScheduled(on: day) {
            let logKey = GoalRoutinePersistence.logKey(routineID: routine.id, day: day)
            let log = resolvedRoutineLogs[logKey] ?? RoutineDayLog()
            let isComplete = log.isComplete(for: routine)
            let remainingSteps = routine.steps.filter {
                !log.completedStepIDs.contains($0.id) && !log.skippedStepIDs.contains($0.id)
            }
            let remainingDuration = remainingSteps.reduce(0) { $0 + max(1, $1.durationMinutes) }
            let totalDuration = max(routine.totalDurationMinutes, remainingDuration)
            let defaultStart: Int? = {
                switch routine.kind {
                case .morning: return prefs.dayStartMinute
                case .evening: return max(prefs.dayStartMinute, prefs.dayEndMinute - max(totalDuration, 30))
                case .custom:  return nil
                }
            }()
            let goalIDs = Array(Set(routine.steps.flatMap { DomainRelationshipService.affectedGoalIDs(forRoutineStep: $0, defaults: defaults) }))
                .sorted { $0.uuidString < $1.uuidString }

            rawItems.append(
                PlannedItem(
                    id: "routine-\(routine.id.uuidString)",
                    itemID: routine.id,
                    sourceType: .routine,
                    title: routine.title,
                    scheduledStartMinute: defaultStart,
                    scheduledEndMinute: defaultStart.map { min(1440, $0 + max(15, totalDuration)) },
                    estimatedDurationMinutes: totalDuration > 0 ? totalDuration : nil,
                    isDurationEstimated: totalDuration > 0,
                    isFixedCommitment: false,
                    priorityScore: routine.kind == .morning ? 72 : 65,
                    priorityLevel: .medium,
                    ordering: 0,
                    completionStatus: isComplete ? .completed : .planned,
                    isOverdue: false,
                    isPaused: false,
                    isRestDay: false,
                    isBlocked: false,
                    isPinnedPriority: false,
                    isRecoverySuggested: false,
                    minimumVersionText: nil,
                    goalIDs: goalIDs,
                    notes: "\(routine.steps.count) خطوات",
                    implementationIntention: nil
                )
            )
        }

        // 5. جلسات التركيز المسجلة اليوم (للاحتساب الواقعي للوقت المنفذ دون افتراضها إنجازاً للهدف)
        let dayFocus = resolvedFocus.filter { $0.dayKey == day.rawValue }
        let focusMinutes = dayFocus.reduce(0) { $0 + $1.durationMinutes }

        // ترتيب العناصر الموحدة
        let sortedItems = rawItems.sorted { lhs, rhs in
            if lhs.completionStatus != rhs.completionStatus {
                return lhs.completionStatus == .planned
            }
            if lhs.priorityScore != rhs.priorityScore {
                return lhs.priorityScore > rhs.priorityScore
            }
            if let s1 = lhs.scheduledStartMinute, let s2 = rhs.scheduledStartMinute, s1 != s2 {
                return s1 < s2
            }
            return lhs.title < rhs.title
        }.enumerated().map { idx, item in
            PlannedItem(
                id: item.id,
                itemID: item.itemID,
                sourceType: item.sourceType,
                title: item.title,
                scheduledStartMinute: item.scheduledStartMinute,
                scheduledEndMinute: item.scheduledEndMinute,
                estimatedDurationMinutes: item.estimatedDurationMinutes,
                isDurationEstimated: item.isDurationEstimated,
                isFixedCommitment: item.isFixedCommitment,
                priorityScore: item.priorityScore,
                priorityLevel: item.priorityLevel,
                ordering: idx,
                completionStatus: item.completionStatus,
                isOverdue: item.isOverdue,
                isPaused: item.isPaused,
                isRestDay: item.isRestDay,
                isBlocked: item.isBlocked,
                isPinnedPriority: item.isPinnedPriority,
                isRecoverySuggested: item.isRecoverySuggested,
                minimumVersionText: item.minimumVersionText,
                goalIDs: item.goalIDs,
                notes: item.notes,
                implementationIntention: item.implementationIntention
            )
        }

        // 6. بناء الكتل الزمنية وتفادي جدولة المتداخل تلقائياً
        let scheduledCandidates = sortedItems.filter { $0.scheduledStartMinute != nil }
        let unscheduledItems = sortedItems.filter { $0.scheduledStartMinute == nil }

        let timeBlocks: [PlanningTimeBlock] = scheduledCandidates.compactMap { item in
            guard let start = item.scheduledStartMinute else { return nil }
            let duration = item.estimatedDurationMinutes ?? defaultTaskDurationMinutes
            let end = min(1440, start + max(15, duration))
            return PlanningTimeBlock(
                id: item.id,
                itemID: item.itemID,
                sourceType: item.sourceType,
                title: item.title,
                startMinute: start,
                endMinute: end,
                durationMinutes: end - start,
                isFixedCommitment: item.isFixedCommitment,
                isReschedulable: !item.isFixedCommitment || item.sourceType == .task,
                isCompleted: item.completionStatus == .completed,
                goalIDs: item.goalIDs
            )
        }.sorted {
            if $0.startMinute != $1.startMinute { return $0.startMinute < $1.startMinute }
            return $0.title < $1.title
        }

        let conflicts = detectSchedulingConflicts(in: timeBlocks)

        // 7. الوقت المتاح والحمل اليومي
        let currentMinuteOfDay: Int = isToday
            ? calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
            : prefs.dayStartMinute

        let availableTime = calculateAvailableTime(
            for: day,
            timeBlocks: timeBlocks,
            sleepLogs: sleepLogs,
            preferences: prefs,
            currentMinuteOfDay: currentMinuteOfDay,
            defaults: defaults
        )

        let workload = estimateDailyLoad(
            items: sortedItems,
            timeBlocks: timeBlocks,
            availableTime: availableTime,
            focusMinutes: focusMinutes,
            conflictsCount: conflicts.count
        )

        let completedItems = sortedItems.filter { $0.completionStatus == .completed }
        let openItems = sortedItems.filter { $0.completionStatus == .planned }
        let completionSummary = DailyCompletionSummary(
            totalPlannedItems: sortedItems.count,
            completedCount: completedItems.count,
            plannedOpenCount: openItems.count,
            skippedCount: sortedItems.filter { $0.completionStatus == .skipped }.count,
            deferredCount: sortedItems.filter { $0.completionStatus == .deferred }.count,
            completedKnownMinutes: completedItems.compactMap(\.estimatedDurationMinutes).reduce(0, +),
            remainingKnownMinutes: openItems.compactMap(\.estimatedDurationMinutes).reduce(0, +)
        )

        let planningStatus: DailyPlanningStatus = {
            if sortedItems.isEmpty { return .empty }
            if openItems.isEmpty && !completedItems.isEmpty { return .completed }
            if !conflicts.isEmpty || workload.level == .overloaded { return .overloaded }
            if workload.level == .heavy || isBusyDay { return .heavy }
            return .balanced
        }()

        return DailyPlan(
            id: "plan-\(day.rawValue)",
            dayKey: day,
            plannedItems: sortedItems,
            timeBlocks: timeBlocks,
            unscheduledItems: unscheduledItems,
            conflicts: conflicts,
            availableTime: availableTime,
            plannedFocusDurationMinutes: focusMinutes,
            workload: workload,
            completionSummary: completionSummary,
            planningStatus: planningStatus,
            highlightedGoalIDs: Array(highlightedGoals),
            isBusyDay: isBusyDay,
            createdAt: now,
            updatedAt: now
        )
    }

    /// يحلل اليوم الحالي بشكل شامل ويصدر التوصيات والخطوة التالية الأكثر فائدة.
    @MainActor
    static func analyzeDay(
        for day: DayKey,
        tasks: [DailyTask] = [],
        habits: [Habit] = [],
        goals: [Goal] = [],
        links: [GoalTaskLink] = [],
        routines: [Routine]? = nil,
        routineLogs: [String: RoutineDayLog]? = nil,
        focusSessions: [FocusSessionRecord]? = nil,
        sleepLogs: [SleepLog] = [],
        taskPriorities: [UUID: TaskPriority] = [:],
        preferences: PlanningPreferences? = nil,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> DayAnalysisReport {
        let plan = buildPlan(
            for: day,
            tasks: tasks,
            habits: habits,
            goals: goals,
            links: links,
            routines: routines,
            routineLogs: routineLogs,
            focusSessions: focusSessions,
            sleepLogs: sleepLogs,
            taskPriorities: taskPriorities,
            preferences: preferences,
            now: now,
            calendar: calendar,
            defaults: defaults
        )

        let routineState = GoalRoutinePersistence.load(defaults: defaults)
        let resolvedRoutines = routines ?? routineState.routines.filter { !$0.isTemplate }
        let resolvedRoutineLogs = routineLogs ?? routineState.routineLogs

        let unfinished = analyzeUnfinishedItems(
            for: day,
            plan: plan,
            habits: habits,
            routines: resolvedRoutines,
            routineLogs: resolvedRoutineLogs,
            calendar: calendar,
            defaults: defaults
        )

        let nextBest = suggestNextAction(
            from: plan,
            unfinished: unfinished,
            goals: goals,
            now: now,
            calendar: calendar,
            defaults: defaults
        )

        let recommendations = generatePlanningRecommendations(
            for: plan,
            unfinished: unfinished,
            goals: goals,
            preferences: preferences ?? PlanningPreferencesStore.load(defaults: defaults)
        )

        let hasSufficientData = !plan.plannedItems.isEmpty || plan.plannedFocusDurationMinutes > 0

        return DayAnalysisReport(
            plan: plan,
            unfinished: unfinished,
            nextBestAction: nextBest,
            recommendations: recommendations,
            hasSufficientData: hasSufficientData,
            isHeuristicEstimate: true
        )
    }

    /// يقترح نقل عنصر غير مكتمل إلى وقت متاح في اليوم نفسه أو إلى يوم لاحق دون تعديل تلقائي.
    static func rescheduleItem(
        _ item: PlannedItem,
        in plan: DailyPlan,
        preferences: PlanningPreferences = .default,
        allowNextDayDeferral: Bool = true
    ) -> RescheduleSuggestion {
        let duration = item.estimatedDurationMinutes ?? defaultTaskDurationMinutes
        if let slot = plan.availableTime.freeWindows.first(where: { $0.durationMinutes >= duration }) {
            let start = slot.startMinute
            let end = min(slot.endMinute, start + duration)
            return RescheduleSuggestion(
                id: "resched-\(item.id)",
                itemID: item.itemID,
                sourceType: item.sourceType,
                title: item.title,
                suggestedDay: plan.dayKey,
                suggestedStartMinute: start,
                suggestedEndMinute: end,
                reason: "تتوفر نافذة فارغة (\(formattedTime(start)) – \(formattedTime(end))) دون تعارض مع الراحة أو الكتل الحالية.",
                isDeferredToFutureDay: false,
                isOptionalRecommendation: true
            )
        }

        let nextDay = plan.dayKey.adding(days: 1)
        return RescheduleSuggestion(
            id: "defer-\(item.id)",
            itemID: item.itemID,
            sourceType: item.sourceType,
            title: item.title,
            suggestedDay: allowNextDayDeferral ? nextDay : plan.dayKey,
            suggestedStartMinute: allowNextDayDeferral ? preferences.dayStartMinute : nil,
            suggestedEndMinute: allowNextDayDeferral ? preferences.dayStartMinute + duration : nil,
            reason: "لا تتوفر مساحة كافية اليوم مع الحفاظ على الوقت الاحتياطي وساعات الراحة؛ يُقترح ترحيل العنصر ليوم غد.",
            isDeferredToFutureDay: allowNextDayDeferral,
            isOptionalRecommendation: true
        )
    }

    /// إعادة توازن اليوم انطلاقاً من اللحظة الحالية (Replan from the current moment)
    /// مع حماية النوم وساعات الهدوء وعدم تكديس كل العناصر المتأخرة في المساء.
    static func rebalanceDay(
        plan: DailyPlan,
        trigger: RebalanceProposal.DisruptionTrigger,
        fromMinute: Int,
        preferences: PlanningPreferences = .default,
        defaults: UserDefaults = .standard
    ) -> RebalanceProposal {
        let quietWindow = effectiveQuietOrSleepWindow(
            for: plan.dayKey,
            sleepLogs: [],
            preferences: preferences,
            defaults: defaults
        )
        let eveningCap = quietWindow.map { min(preferences.dayEndMinute, $0.startMinute) } ?? preferences.dayEndMinute
        let safeStart = min(max(fromMinute, preferences.dayStartMinute), eveningCap)
        let rawRemaining = max(0, eveningCap - safeStart)
        let buffer = Int((Double(rawRemaining) * min(max(preferences.bufferRatio, 0.1), 0.4)).rounded())
        var remainingBudget = max(0, rawRemaining - buffer)

        let openItems = plan.plannedItems
            .filter { $0.completionStatus == .planned && !$0.isBlocked }
            .sorted {
                if $0.priorityScore != $1.priorityScore { return $0.priorityScore > $1.priorityScore }
                return $0.ordering < $1.ordering
            }

        var keepToday: [PlannedItem] = []
        var deferredSuggestions: [RescheduleSuggestion] = []
        var cursorMinute = safeStart

        for item in openItems {
            let cost = item.estimatedDurationMinutes ?? defaultTaskDurationMinutes
            let gap = keepToday.isEmpty ? 0 : preferences.breakMinutesBetweenBlocks
            if cost + gap <= remainingBudget && (cursorMinute + gap + cost) <= eveningCap {
                let start = cursorMinute + gap
                let end = start + cost
                keepToday.append(
                    PlannedItem(
                        id: item.id,
                        itemID: item.itemID,
                        sourceType: item.sourceType,
                        title: item.title,
                        scheduledStartMinute: start,
                        scheduledEndMinute: end,
                        estimatedDurationMinutes: item.estimatedDurationMinutes,
                        isDurationEstimated: item.isDurationEstimated,
                        isFixedCommitment: item.isFixedCommitment,
                        priorityScore: item.priorityScore,
                        priorityLevel: item.priorityLevel,
                        ordering: keepToday.count,
                        completionStatus: item.completionStatus,
                        isOverdue: item.isOverdue,
                        isPaused: item.isPaused,
                        isRestDay: item.isRestDay,
                        isBlocked: item.isBlocked,
                        isPinnedPriority: item.isPinnedPriority,
                        isRecoverySuggested: item.isRecoverySuggested,
                        minimumVersionText: item.minimumVersionText,
                        goalIDs: item.goalIDs,
                        notes: item.notes,
                        implementationIntention: item.implementationIntention
                    )
                )
                remainingBudget -= (cost + gap)
                cursorMinute = end
            } else {
                let nextDay = plan.dayKey.adding(days: 1)
                deferredSuggestions.append(
                    RescheduleSuggestion(
                        id: "rebalance-defer-\(item.id)",
                        itemID: item.itemID,
                        sourceType: item.sourceType,
                        title: item.title,
                        suggestedDay: nextDay,
                        suggestedStartMinute: preferences.dayStartMinute,
                        suggestedEndMinute: preferences.dayStartMinute + cost,
                        reason: "تجاوز المتبقي من سعة اليوم بعد حفظ الوقت الاحتياطي وساعات الراحة؛ ترحيله يمنع إرهاق المساء.",
                        isDeferredToFutureDay: true,
                        isOptionalRecommendation: true
                    )
                )
            }
        }

        let summary: String
        if deferredSuggestions.isEmpty {
            summary = "يمكن استيعاب جميع العناصر المتبقية (\(keepToday.count)) من الآن حتى \(formattedTime(eveningCap)) مع الحفاظ على الوقت الاحتياطي."
        } else {
            summary = "يوم متغير لا يعني يوماً فاشلاً: احتفظ بـ \(keepToday.count) أولويات لليوم، واقترحنا ترحيل \(deferredSuggestions.count) عناصر للغد لحماية راحتك."
        }

        return RebalanceProposal(
            trigger: trigger,
            replannedFromMinute: safeStart,
            keepTodayItems: keepToday,
            rescheduleSuggestions: deferredSuggestions,
            protectedQuietAndSleep: true,
            summaryText: summary,
            isAutomaticMutation: false
        )
    }

    /// يحدد الخطوة التالية الأكثر فائدة مع تفسير واضح للأدلة.
    @MainActor
    static func suggestNextAction(
        from plan: DailyPlan,
        unfinished: UnfinishedItemsAnalysis,
        goals: [Goal] = [],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> DailyNextBestAction {
        let openActionable = plan.plannedItems.filter { $0.completionStatus == .planned && !$0.isBlocked }

        guard let top = openActionable.first else {
            if !plan.plannedItems.isEmpty && plan.completionSummary.completedCount == plan.plannedItems.count {
                return DailyNextBestAction(
                    itemID: nil,
                    sourceType: nil,
                    title: "أنهيت كل ما في خطة اليوم",
                    reason: "جميع العناصر المخططة لليوم مكتملة.",
                    supportingEvidence: ["المكتمل: \(plan.completionSummary.completedCount)/\(plan.completionSummary.totalPlannedItems)"],
                    suggestedDurationMinutes: nil,
                    implementationIntention: nil,
                    isHeuristicEstimate: true
                )
            }
            return DailyNextBestAction(
                itemID: nil,
                sourceType: nil,
                title: "ابدأ بتحديد أولوية واحدة خفيفة",
                reason: "لا توجد عناصر متاحة للتنفيذ حالياً في خطة اليوم.",
                supportingEvidence: ["الوقت المفتوح المتبقي: \(formattedDuration(plan.availableTime.remainingOpenMinutes))"],
                suggestedDurationMinutes: 15,
                implementationIntention: nil,
                isHeuristicEstimate: true
            )
        }

        var evidence: [String] = []
        if top.isOverdue {
            evidence.append("مهمة متأخرة تتطلب حسمها أو ترحيلها")
        }
        if top.priorityLevel == .high || top.isPinnedPriority {
            evidence.append("أولوية عالية / مثبتة لليوم")
        }
        if top.isRecoverySuggested {
            evidence.append("عادة في مرحلة تعافٍ — النسخة المصغرة تكفي للحفاظ على الزخم")
        }
        if !top.goalIDs.isEmpty,
           let goalTitle = goals.first(where: { top.goalIDs.contains($0.id) })?.title {
            evidence.append("يدعم الهدف: «\(goalTitle)»")
        }
        if let mins = top.estimatedDurationMinutes {
            evidence.append("المدة التقديرية: \(formattedDuration(mins))")
        }
        if evidence.isEmpty {
            evidence.append("أعلى عنصر جاهز للتنفيذ في الترتيب الحالي")
        }

        return DailyNextBestAction(
            itemID: top.itemID,
            sourceType: top.sourceType,
            title: top.title,
            reason: top.isRecoverySuggested
                ? "البدء بالنسخة المصغرة أسهل بوابة للعودة دون ضغط."
                : "يتصدر الأولوية بناءً على الجاهزية، الموعد، والأثر المتاح في الوقت الحالي.",
            supportingEvidence: evidence,
            suggestedDurationMinutes: top.estimatedDurationMinutes,
            implementationIntention: top.implementationIntention,
            isHeuristicEstimate: true
        )
    }

    /// يحسب الوقت المتاح والوقت الاحتياطي والنوافذ الفارغة مع احترام ساعات الهدوء والنوم.
    static func calculateAvailableTime(
        for day: DayKey,
        timeBlocks: [PlanningTimeBlock],
        sleepLogs: [SleepLog] = [],
        preferences: PlanningPreferences = .default,
        currentMinuteOfDay: Int? = nil,
        defaults: UserDefaults = .standard
    ) -> AvailableTimeBreakdown {
        let dayStart = min(max(preferences.dayStartMinute, 0), 1380)
        let quietWindow = effectiveQuietOrSleepWindow(
            for: day,
            sleepLogs: sleepLogs,
            preferences: preferences,
            defaults: defaults
        )
        let effectiveDayEnd: Int = {
            if let quietWindow, quietWindow.startMinute > dayStart && quietWindow.startMinute < preferences.dayEndMinute {
                return quietWindow.startMinute
            }
            return min(max(preferences.dayEndMinute, dayStart + 60), 1440)
        }()

        let effectiveStart = min(max(currentMinuteOfDay ?? dayStart, dayStart), effectiveDayEnd)
        let totalSpan = max(0, effectiveDayEnd - dayStart)
        let sleepQuietMinutes = max(0, 1440 - (effectiveDayEnd - dayStart))

        // دمج الفترات المحجوزة لاكتشاف النوافذ الفارغة بدقة دون عدّ التداخلات مرتين
        let activeIntervals: [(start: Int, end: Int)] = timeBlocks
            .filter { !$0.isCompleted && $0.endMinute > effectiveStart && $0.startMinute < effectiveDayEnd }
            .map { (max(effectiveStart, $0.startMinute), min(effectiveDayEnd, $0.endMinute)) }
            .sorted { $0.start < $1.start }

        var mergedIntervals: [(start: Int, end: Int)] = []
        for interval in activeIntervals {
            if let last = mergedIntervals.last, interval.start <= last.end {
                mergedIntervals[mergedIntervals.count - 1].end = max(last.end, interval.end)
            } else {
                mergedIntervals.append(interval)
            }
        }

        let committedFromNow = mergedIntervals.reduce(0) { $0 + ($1.end - $1.start) }
        let fixedCommitted = timeBlocks.filter(\.isFixedCommitment).reduce(0) { $0 + $1.durationMinutes }

        var freeWindows: [TimeWindowSlot] = []
        var cursor = effectiveStart
        for interval in mergedIntervals {
            if interval.start > cursor {
                freeWindows.append(TimeWindowSlot(startMinute: cursor, endMinute: interval.start))
            }
            cursor = max(cursor, interval.end)
        }
        if cursor < effectiveDayEnd {
            freeWindows.append(TimeWindowSlot(startMinute: cursor, endMinute: effectiveDayEnd))
        }

        let rawAvailable = max(0, effectiveDayEnd - effectiveStart)
        let ratio = min(max(preferences.bufferRatio, 0.05), 0.50)
        let buffer = Int((Double(rawAvailable) * ratio).rounded())
        let usable = max(0, rawAvailable - buffer)
        let remainingOpen = max(0, rawAvailable - committedFromNow)

        return AvailableTimeBreakdown(
            dayStartMinute: dayStart,
            dayEndMinute: effectiveDayEnd,
            currentEffectiveMinute: effectiveStart,
            totalDaySpanMinutes: totalSpan,
            sleepAndQuietMinutes: sleepQuietMinutes,
            fixedCommittedMinutes: fixedCommitted,
            rawAvailableMinutes: rawAvailable,
            reservedBufferMinutes: buffer,
            usableCapacityMinutes: usable,
            remainingOpenMinutes: remainingOpen,
            freeWindows: freeWindows
        )
    }

    /// يكتشف التعارضات الزمنية بين كتل `PlanningTimeBlock`.
    static func detectSchedulingConflicts(in blocks: [PlanningTimeBlock]) -> [PlannerConflict] {
        let converted = blocks.map {
            PlannerTimeBlock(
                id: $0.id,
                entityID: $0.itemID,
                kind: $0.sourceType == .habit ? .habit : .task,
                title: $0.title,
                subtitle: nil,
                startMinute: $0.startMinute,
                durationMinutes: $0.durationMinutes,
                isDone: $0.isCompleted,
                isOverdue: false,
                icon: "clock"
            )
        }
        return detectConflicts(in: converted)
    }

    /// يقدّر الحمل اليومي والمعرفي مع فصل واضح لعناصر المدة غير المعروفة.
    static func estimateDailyLoad(
        items: [PlannedItem],
        timeBlocks: [PlanningTimeBlock],
        availableTime: AvailableTimeBreakdown,
        focusMinutes: Int,
        conflictsCount: Int
    ) -> DailyWorkloadAssessment {
        let openItems = items.filter { $0.completionStatus == .planned }
        let knownMinutes = openItems.compactMap(\.estimatedDurationMinutes).reduce(0, +)
        let unknownCount = openItems.filter { $0.estimatedDurationMinutes == nil }.count
        let contextSwitches = max(0, timeBlocks.count - 1)

        if items.isEmpty {
            return DailyWorkloadAssessment(
                level: .insufficientData,
                plannedKnownMinutes: 0,
                fixedCommitmentMinutes: 0,
                availableMinutes: availableTime.rawAvailableMinutes,
                reservedBufferMinutes: availableTime.reservedBufferMinutes,
                usableCapacityMinutes: availableTime.usableCapacityMinutes,
                focusMinutesPlanned: focusMinutes,
                unknownDurationItemCount: 0,
                contextSwitchCount: 0,
                hasSufficientDurationData: false,
                isHeuristicEstimate: true,
                summaryText: "لا توجد أنشطة مخططة بعد لتقدير الحمل اليومي."
            )
        }

        let hasSufficientDuration = knownMinutes > 0 && unknownCount <= openItems.count / 2
        let capacity = max(1, availableTime.usableCapacityMinutes)
        let loadRatio = Double(knownMinutes) / Double(capacity)

        let level: DailyWorkloadLevel
        if !hasSufficientDuration && knownMinutes == 0 {
            level = .insufficientData
        } else if conflictsCount > 0 || loadRatio > 1.05 {
            level = .overloaded
        } else if loadRatio >= 0.80 || contextSwitches >= 6 {
            level = .heavy
        } else if loadRatio >= 0.35 {
            level = .balanced
        } else {
            level = .light
        }

        let summary: String
        switch level {
        case .light:
            summary = "حمل خفيف (\(formattedDuration(knownMinutes))) مع مساحة مريحة للتركيز والراحة."
        case .balanced:
            summary = "حمل متوازن (\(formattedDuration(knownMinutes)) من أصل \(formattedDuration(availableTime.usableCapacityMinutes)) سعة صافية)."
        case .heavy:
            summary = "يوم مزدحم (\(formattedDuration(knownMinutes))) — يُنصح بالاكتفاء بالأولويات وتقليص التشتت."
        case .overloaded:
            summary = "حمل مفرط: الوقت المطلوب (\(formattedDuration(knownMinutes))) يتجاوز السعة الآمنة أو يتضمن تعارضات."
        case .insufficientData:
            summary = "توجد \(unknownCount) عناصر بدون مدة تقديرية؛ قدّر مدتها لحساب الحمل بدقة أفضل."
        }

        return DailyWorkloadAssessment(
            level: level,
            plannedKnownMinutes: knownMinutes,
            fixedCommitmentMinutes: availableTime.fixedCommittedMinutes,
            availableMinutes: availableTime.rawAvailableMinutes,
            reservedBufferMinutes: availableTime.reservedBufferMinutes,
            usableCapacityMinutes: availableTime.usableCapacityMinutes,
            focusMinutesPlanned: focusMinutes,
            unknownDurationItemCount: unknownCount,
            contextSwitchCount: contextSwitches,
            hasSufficientDurationData: hasSufficientDuration,
            isHeuristicEstimate: true,
            summaryText: summary
        )
    }

    /// يحلل العناصر غير المكتملة دون خلط حالات التأخير أو التعافي أو المهام المحظورة.
    @MainActor
    static func analyzeUnfinishedItems(
        for day: DayKey,
        plan: DailyPlan,
        habits: [Habit],
        routines: [Routine],
        routineLogs: [String: RoutineDayLog],
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> UnfinishedItemsAnalysis {
        let openItems = plan.plannedItems.filter { $0.completionStatus == .planned }
        let overdueTasks = openItems.filter { $0.sourceType == .task && $0.isOverdue }.map(\.itemID)
        let unscheduledTasks = openItems.filter { $0.sourceType == .task && $0.scheduledStartMinute == nil }.map(\.itemID)
        let blockedTasks = openItems.filter { $0.sourceType == .task && $0.isBlocked }.map(\.itemID)
        let pendingHabits = openItems.filter { $0.sourceType == .habit }.map(\.itemID)
        let recoveryHabits = openItems.filter { $0.sourceType == .habit && $0.isRecoverySuggested }.map(\.itemID)

        let incompleteRoutines = routines.compactMap { routine -> UUID? in
            guard !routine.isTemplate, routine.isScheduled(on: day) else { return nil }
            let key = GoalRoutinePersistence.logKey(routineID: routine.id, day: day)
            let log = routineLogs[key] ?? RoutineDayLog()
            return log.isComplete(for: routine) ? nil : routine.id
        }

        return UnfinishedItemsAnalysis(
            overdueTaskIDs: overdueTasks,
            unscheduledTaskIDs: unscheduledTasks,
            pendingHabitIDs: pendingHabits,
            recoveryHabitIDs: recoveryHabits,
            incompleteRoutineIDs: incompleteRoutines,
            blockedTaskIDs: blockedTasks,
            totalOpenCount: openItems.count
        )
    }

    /// يولّد توصيات تخطيط ذكية ومحدودة (بحد أقصى 3 توصيات، 1 primary كحد أقصى) مبنية على الأدلة.
    static func generatePlanningRecommendations(
        for plan: DailyPlan,
        unfinished: UnfinishedItemsAnalysis,
        goals: [Goal] = [],
        preferences: PlanningPreferences = .default
    ) -> [DailyPlanningRecommendation] {
        var candidates: [DailyPlanningRecommendation] = []

        if let firstConflict = plan.conflicts.first {
            candidates.append(
                DailyPlanningRecommendation(
                    id: "rec-conflict-\(plan.dayKey.rawValue)",
                    title: "تعارض زمني بين «\(firstConflict.firstTitle)» و«\(firstConflict.secondTitle)»",
                    reason: "الكتلتان متداخلتان بمقدار \(firstConflict.overlapMinutes) دقيقة.",
                    supportingEvidence: "تداخل من \(formattedTime(firstConflict.startMinute)) إلى \(formattedTime(firstConflict.endMinute)).",
                    suggestedAction: "حرّك إحدى الكتلتين إلى نافذة فارغة أو اجعلها مرنة بدون وقت ثابت.",
                    priority: .secondary,
                    confidence: .high,
                    isHeuristicEstimate: false,
                    isOptionalRecommendation: true
                )
            )
        }

        if plan.workload.level == .overloaded {
            candidates.append(
                DailyPlanningRecommendation(
                    id: "rec-overload-\(plan.dayKey.rawValue)",
                    title: "خفّف ازدحام اليوم واحفظ وقتك الاحتياطي",
                    reason: "مجموع المدد المخططة يتجاوز السعة المتاحة الآمنة.",
                    supportingEvidence: "المخطط \(formattedDuration(plan.workload.plannedKnownMinutes)) مقابل سعة \(formattedDuration(plan.workload.usableCapacityMinutes)).",
                    suggestedAction: "رحّل مهمة غير عاجلة إلى الغد أو فعّل النسخة المصغرة للعادات اليوم.",
                    priority: .secondary,
                    confidence: .high,
                    isHeuristicEstimate: true,
                    isOptionalRecommendation: true
                )
            )
        }

        if let recoveryHabit = plan.plannedItems.first(where: { $0.sourceType == .habit && $0.isRecoverySuggested && $0.completionStatus == .planned }) {
            let minStep = recoveryHabit.minimumVersionText ?? recoveryHabit.title
            candidates.append(
                DailyPlanningRecommendation(
                    id: "rec-recovery-habit-\(recoveryHabit.itemID.uuidString)",
                    title: "ابدأ بالنسخة المصغرة لعادة «\(recoveryHabit.title)»",
                    reason: "العادة في مرحلة تعافٍ؛ خطوة صغيرة تحمي الاستمرارية دون إرهاق.",
                    supportingEvidence: "الخطوة المقترحة: \(minStep)",
                    suggestedAction: "نفّذ النسخة المصغرة اليوم لإبقاء الإيقاع مفتوحاً.",
                    priority: .secondary,
                    confidence: .high,
                    isHeuristicEstimate: true,
                    isOptionalRecommendation: true
                )
            )
        }

        if plan.workload.level != .overloaded,
           let firstFree = plan.availableTime.freeWindows.first(where: { $0.durationMinutes >= 25 }),
           let shortUnscheduled = plan.unscheduledItems.first(where: { $0.completionStatus == .planned && !$0.isBlocked }) {
            candidates.append(
                DailyPlanningRecommendation(
                    id: "rec-free-slot-\(shortUnscheduled.itemID.uuidString)",
                    title: "استثمر الفترة المتاحة لـ «\(shortUnscheduled.title)»",
                    reason: "تتوفر فترة فارغة مناسبة دون تعارض مع جدولك.",
                    supportingEvidence: "نافذة متاحة: \(formattedTime(firstFree.startMinute)) – \(formattedTime(firstFree.endMinute)) (\(formattedDuration(firstFree.durationMinutes))).",
                    suggestedAction: "خصّص جلسة قصيرة داخل هذه الفترة ثم أبقِ بقية الهامش مفتوحاً.",
                    priority: .secondary,
                    confidence: .medium,
                    isHeuristicEstimate: true,
                    isOptionalRecommendation: true
                )
            )
        }

        if plan.workload.unknownDurationItemCount > 0 && candidates.count < maxRecommendations {
            candidates.append(
                DailyPlanningRecommendation(
                    id: "rec-unknown-duration-\(plan.dayKey.rawValue)",
                    title: "قدّر مدة العناصر غير المحددة (\(plan.workload.unknownDurationItemCount))",
                    reason: "غياب المدة التقديرية يقلل دقة حساب السعة المتبقية.",
                    supportingEvidence: "\(plan.workload.unknownDurationItemCount) عناصر بدون مدة مسجلة.",
                    suggestedAction: "أضف تقديراً تقريبياً للمهمة قبل تثبيتها في الجدول.",
                    priority: .secondary,
                    confidence: .medium,
                    isHeuristicEstimate: false,
                    isOptionalRecommendation: true
                )
            )
        }

        let capped = Array(candidates.prefix(maxRecommendations))
        return capped.enumerated().map { idx, rec in
            DailyPlanningRecommendation(
                id: rec.id,
                title: rec.title,
                reason: rec.reason,
                supportingEvidence: rec.supportingEvidence,
                suggestedAction: rec.suggestedAction,
                priority: idx == 0 ? .primary : .secondary,
                confidence: rec.confidence,
                isHeuristicEstimate: rec.isHeuristicEstimate,
                isOptionalRecommendation: true
            )
        }
    }

    // MARK: - أدوات داخلية مساعدة للجدولة والأولويات

    private static func isHabitEligibleForDayPlan(
        _ habit: Habit,
        on day: DayKey,
        snapshot: HabitGuidanceSnapshot? = nil,
        calendar: Calendar,
        defaults: UserDefaults
    ) -> Bool {
        let profile = snapshot?.smartReport.schedule ?? HabitSmartEngine.resolveScheduleProfile(
            for: habit,
            on: day,
            calendar: calendar,
            defaults: defaults
        )
        switch profile.kind {
        case .daily, .scheduledWeekdays:
            return habit.isScheduled(on: day)
        case .flexibleWeekly:
            // العادة الأسبوعية المرنة لا تُدرج في اليوم إذا اكتمل هدف الأسبوع بالفعل ولم تُنجز في هذا اليوم تحديداً
            return !profile.weeklyTargetMet || habit.isCompleted(on: day)
        }
    }

    private nonisolated static func goalAttentionRank(_ state: GoalIntelligenceEngine.GoalHealthState) -> Int {
        switch state {
        case .overdue:          return 6
        case .behindSchedule:   return 5
        case .stalled:          return 4
        case .atRisk:           return 3
        case .onTrack:          return 2
        case .notStarted:       return 1
        default:                return 0
        }
    }

    private static func computeTaskPriorityScore(
        task: DailyTask,
        priority: TaskPriority,
        isOverdue: Bool,
        isPinned: Bool,
        isBlocked: Bool,
        goalIDs: [UUID],
        goalReports: [UUID: GoalIntelligenceEngine.GoalIntelligenceReport]
    ) -> Double {
        if isBlocked { return 5 }
        var score: Double = 40
        if isPinned { score += 30 }
        if isOverdue { score += 28 }
        switch priority {
        case .high:   score += 24
        case .medium: score += 12
        case .low:    score += 4
        case .none:   break
        }
        // ارتباط المهمة بهدف مهم يضيف وزناً معتدلاً فقط دون جعل كل مهمة مرتبطة بهدف عاجلة تلقائياً
        let maxGoalAttention = goalIDs
            .compactMap { goalReports[$0]?.state }
            .map(goalAttentionRank)
            .max() ?? 0
        if maxGoalAttention >= 3 {
            score += 10
        } else if !goalIDs.isEmpty {
            score += 3
        }
        return score
    }

    private static func computeHabitPriorityScore(
        smart: HabitSmartEngine.HabitIntelligenceReport,
        recovery: HabitRecoveryEngine.HabitRecoveryReport,
        isPinned: Bool,
        goalIDs: [UUID],
        goalReports: [UUID: GoalIntelligenceEngine.GoalIntelligenceReport]
    ) -> Double {
        var score: Double = 42
        if isPinned { score += 26 }
        switch recovery.state {
        case .recoverySuggested, .missed: score += 18
        case .atRisk, .recovering:        score += 14
        default:                          break
        }
        if smart.maturity.currentStreak >= 3 {
            score += 8
        }
        let maxGoalAttention = goalIDs
            .compactMap { goalReports[$0]?.state }
            .map(goalAttentionRank)
            .max() ?? 0
        if maxGoalAttention >= 3 {
            score += 6
        }
        return score
    }

    private static func effectiveQuietOrSleepWindow(
        for day: DayKey,
        sleepLogs: [SleepLog],
        preferences: PlanningPreferences,
        defaults: UserDefaults
    ) -> (startMinute: Int, endMinute: Int)? {
        guard preferences.respectQuietHours else { return nil }
        if defaults.bool(forKey: AppSettingsKeys.quietHoursEnabled) {
            let start = defaults.integer(forKey: AppSettingsKeys.quietStartMinutes)
            let end = defaults.integer(forKey: AppSettingsKeys.quietEndMinutes)
            if start != end {
                return (start, end)
            }
        }
        if sleepLogs.first(where: { $0.dayKey == day.rawValue }) != nil {
            return (22 * 60 + 30, 6 * 60)
        }
        return nil
    }

    /// يجمع توصيات المخطط اليومي والعادات/التعافي والأهداف في قائمة موحدة غير مكررة (Phase 3F / 3G).
    @MainActor
    static func unifiedRecommendations(
        from report: DayAnalysisReport,
        habitSnapshots: [UUID: HabitGuidanceSnapshot] = [:],
        goalReports: [GoalIntelligenceEngine.GoalIntelligenceReport] = [],
        observedAt: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [UnifiedRecommendation] {
        let endOfDay = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: observedAt)
        var candidates: [UnifiedRecommendation] = report.recommendations.map { rec in
            let dedupKey: String = {
                if rec.id.hasPrefix("rec-recovery-habit-") {
                    let uuidPart = rec.id.replacingOccurrences(of: "rec-recovery-habit-", with: "")
                    return "habit:\(uuidPart):recovery"
                }
                return rec.id
            }()
            let targetEntityID: UUID? = {
                if rec.id.hasPrefix("rec-recovery-habit-") {
                    return UUID(uuidString: rec.id.replacingOccurrences(of: "rec-recovery-habit-", with: ""))
                }
                if rec.id.hasPrefix("rec-free-slot-") {
                    return UUID(uuidString: rec.id.replacingOccurrences(of: "rec-free-slot-", with: ""))
                }
                return nil
            }()
            let category: RecommendationCategory = rec.id.contains("overload") ? .workload : .planning
            let conflictGroup: String? = (rec.id.hasPrefix("rec-overload-") || rec.id.hasPrefix("rec-free-slot-"))
                ? "workload:daily:\(report.plan.dayKey.rawValue)"
                : nil
            let conflictPolarity: String? = rec.id.hasPrefix("rec-overload-")
                ? "reduce"
                : (rec.id.hasPrefix("rec-free-slot-") ? "expand" : nil)
            return UnifiedRecommendation(
                id: rec.id,
                dedupKey: dedupKey,
                sourceEngine: .dailyPlanner,
                category: category,
                title: rec.title,
                explanation: rec.reason,
                evidence: rec.supportingEvidence,
                priority: rec.priority == .primary ? .primary : .secondary,
                confidence: rec.confidence == .high ? .high : (rec.confidence == .medium ? .medium : .low),
                dataSufficiency: report.hasSufficientData ? .sufficient : .insufficient,
                basis: rec.isHeuristicEstimate ? .heuristicEstimate : .observedFact,
                suggestedAction: rec.suggestedAction,
                targetEntityID: targetEntityID,
                observedContext: .dailyPlan,
                observedAt: observedAt,
                validUntil: endOfDay,
                conflictGroup: conflictGroup,
                conflictPolarity: conflictPolarity,
                timeWindowLabel: "اليوم",
                priorityReason: rec.priority == .primary ? "الأعلى تأثيراً في خطة اليوم الحالية" : "توصية مساعدة لتحسين التوازن اليومي",
                invalidationCondition: "تتحدث عند تعديل جدول اليوم أو إكمال العناصر"
            )
        }

        for snap in habitSnapshots.values where !snap.isRestOrPausedToday {
            candidates.append(contentsOf: snap.recommendations)
        }

        for goalReport in goalReports {
            candidates.append(contentsOf: GoalIntelligenceEngine.unifiedRecommendations(from: goalReport, observedAt: observedAt, calendar: calendar))
        }

        return RecommendationAggregator.aggregate(candidates, for: .dailyPlan, asOf: observedAt, maxCount: maxRecommendations)
    }

    // MARK: - المرحلة 5C: التخطيط الأسبوعي الواقعي وإعدادات بداية الأسبوع

    /// يحدد بداية الأسبوع الفعلية: من تفضيلات المستخدم إن وُجدت، وإلا من تقويم اللغة/الجهاز.
    static func effectiveFirstWeekday(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .gregorian()
    ) -> Int {
        let override = defaults.integer(forKey: AppSettingsKeys.weekStartWeekdayOverride)
        if (1...7).contains(override) {
            return override
        }
        return calendar.firstWeekday
    }

    /// يولّد مسودة خطة أسبوعية واقعية (7 أيام) بناءً على التوفر الفعلي والالتزامات المثبتة،
    /// دون تعديل تلقائي للمهام أو اختراع مدد غير معروفة، ودون اعتماد تلقائي.
    @MainActor
    static func generateWeeklyDraft(
        startingFrom startDay: DayKey,
        tasks: [DailyTask] = [],
        habits: [Habit] = [],
        goals: [Goal] = [],
        links: [GoalTaskLink] = [],
        sleepLogs: [SleepLog] = [],
        preferences: PlanningPreferences? = nil,
        existingDraft: WeeklyPlanDraft? = nil,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> WeeklyPlanDraft {
        let prefs = preferences ?? PlanningPreferencesStore.load(defaults: defaults)
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: startDay.date(in: calendar.timeZone))
        let wkKey = String(format: "%04d-W%02d", comps.yearForWeekOfYear ?? 2026, comps.weekOfYear ?? 1)

        var suggestions: [WeeklyPlanSuggestion] = []
        var totalAvailable = 0
        var totalPlanned = 0

        let pinnedByItemID = Dictionary(
            (existingDraft?.suggestions ?? []).filter(\.isPinnedCommitment).map { ($0.itemID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        for offset in 0..<7 {
            let day = startDay.adding(days: offset)
            let plan = buildPlan(
                for: day,
                tasks: tasks,
                habits: habits,
                goals: goals,
                links: links,
                sleepLogs: sleepLogs,
                preferences: prefs,
                now: now,
                calendar: calendar,
                defaults: defaults
            )
            totalAvailable += plan.availableTime.usableCapacityMinutes
            totalPlanned += plan.workload.plannedKnownMinutes

            for item in plan.plannedItems where item.completionStatus == .planned {
                if let pinned = pinnedByItemID[item.itemID] {
                    suggestions.append(pinned)
                    continue
                }
                suggestions.append(
                    WeeklyPlanSuggestion(
                        itemID: item.itemID,
                        sourceType: item.sourceType,
                        title: item.title,
                        suggestedDayKey: day.rawValue,
                        suggestedStartMinute: item.scheduledStartMinute,
                        estimatedDurationMinutes: item.estimatedDurationMinutes,
                        isPinnedCommitment: item.isFixedCommitment || item.isPinnedPriority,
                        isExcluded: false
                    )
                )
            }
        }

        return WeeklyPlanDraft(
            weekKey: wkKey,
            startDayKey: startDay.rawValue,
            isApproved: false,
            approvedAt: nil,
            suggestions: suggestions,
            availableMinutesTotal: totalAvailable,
            plannedMinutesTotal: totalPlanned,
            updatedAt: now
        )
    }

    /// يطبّق مسودة الأسبوع المعتمدة صراحة على المهام/العادات غير المستبعدة فقط.
    @MainActor
    static func applyApprovedWeeklyDraft(
        _ draft: WeeklyPlanDraft,
        tasks: [DailyTask],
        habits: [Habit],
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) {
        for suggestion in draft.suggestions where !suggestion.isExcluded {
            guard let targetDay = DayKey(rawValue: suggestion.suggestedDayKey) else { continue }
            switch suggestion.sourceType {
            case .task:
                if let task = tasks.first(where: { $0.id == suggestion.itemID }) {
                    task.day = targetDay.date(in: calendar.timeZone)
                }
                if let start = suggestion.suggestedStartMinute {
                    let duration = suggestion.estimatedDurationMinutes ?? defaultTaskDurationMinutes
                    scheduleTask(suggestion.itemID, startMinute: start, durationMinutes: duration, defaults: defaults)
                }
            case .habit:
                if let habit = habits.first(where: { $0.id == suggestion.itemID }),
                   let start = suggestion.suggestedStartMinute {
                    habit.reminderMinutes = start
                }
            default:
                break
            }
        }
    }
}
