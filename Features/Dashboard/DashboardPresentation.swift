import Foundation
import SwiftUI

// MARK: - الحالات التكيفية للوحة اليوم (Phase 5B Adaptive States)

/// الحالات السلوكية الأربع للوحة القيادة اليومية (Phase 5B).
nonisolated enum DashboardAdaptiveState: String, Equatable, Sendable {
    case emptyStart
    case busyDay
    case endOfDay
    case normalDay

    func title(isEnglish: Bool) -> String {
        switch self {
        case .emptyStart: return isEnglish ? "Fresh Start" : "بداية جديدة"
        case .busyDay:    return isEnglish ? "Busy Day Mode" : "وضع اليوم المزدحم"
        case .endOfDay:   return isEnglish ? "Evening Wrap-Up" : "ختام اليوم"
        case .normalDay:  return isEnglish ? "Today's Studio" : "يومك الآن"
        }
    }

    func subtitle(isEnglish: Bool) -> String {
        switch self {
        case .emptyStart:
            return isEnglish
                ? "Start with one habit, task, or goal to bring your day into focus."
                : "ابدأ بعادة أو مهمة أو هدف واحد لتتجمع لوحة يومك بوضوح."
        case .busyDay:
            return isEnglish
                ? "Focused on your top priorities and minimum viable habits."
                : "تركيز على أهم الأولويات والنسخ المصغّرة من عاداتك دون ضغط."
        case .endOfDay:
            return isEnglish
                ? "Review what you finished and gently wrap up or defer what remains."
                : "راجع ما أنجزته اليوم وأغلق يومك بهدوء أو أجّل المتبقي للغد."
        case .normalDay:
            return isEnglish
                ? "A calm view of what matters most right now."
                : "نظرة هادئة على أهم ما يستحق تركيزك الآن."
        }
    }
}

// MARK: - إدارة إخفاء/تأجيل التوصية الأساسية في لوحة اليوم

nonisolated enum DashboardRecommendationDismissalStore {
    private static let keyPrefix = "dashboardDismissedRecommendation_"

    static func isDismissed(
        dedupKey: String,
        on day: DayKey,
        defaults: UserDefaults = .standard
    ) -> Bool {
        let key = storageKey(for: day)
        let saved = defaults.stringArray(forKey: key) ?? []
        return saved.contains(dedupKey)
    }

    static func dismiss(
        dedupKey: String,
        on day: DayKey,
        defaults: UserDefaults = .standard
    ) {
        let key = storageKey(for: day)
        var saved = defaults.stringArray(forKey: key) ?? []
        if !saved.contains(dedupKey) {
            saved.append(dedupKey)
            defaults.set(saved, forKey: key)
        }
    }

    static func clearAll(on day: DayKey, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey(for: day))
    }

    private static func storageKey(for day: DayKey) -> String {
        "\(keyPrefix)\(day.rawValue)"
    }
}

// MARK: - نماذج العرض المهيكلة للوحة اليوم

/// عنصر أولوية يومية (مهمة أو عادة فقط — لا تُعامل الأهداف كمهام).
struct DashboardPriorityItemModel: Identifiable, Equatable {
    enum Kind: Equatable {
        case task
        case habit
    }

    let id: UUID
    let kind: Kind
    let title: String
    let subtitle: String?
    let isDone: Bool
    let isOverdue: Bool
    let isPinned: Bool
    let streakDays: Int
    let linkedGoalTitle: String?
    let tint: Color
    let systemImage: String
}

/// مهمة مرتبطة بهدف يمكن إكمالها مباشرة من بطاقة الهدف.
struct DashboardLinkedTaskItem: Identifiable, Equatable {
    let id: UUID
    let title: String
    let isDone: Bool
    let isOverdue: Bool
}

/// نقطة يومية في رسم الإيقاع الأسبوعي (7 أيام).
struct DashboardRhythmDay: Identifiable, Equatable {
    var id: DayKey { dayKey }
    let dayKey: DayKey
    let shortLabel: String
    let completionRate: Double
    let isToday: Bool
}

/// مهمة قادمة أو متأخرة في قسم المواعيد النهائية.
struct DashboardDeadlineTask: Identifiable, Equatable {
    let id: UUID
    let title: String
    let day: Date
    let isOverdue: Bool
}

/// ملخص تقدم الأهداف مع فصل صارم بين التقدم المباشر وإشارات الدعم.
struct DashboardGoalGlimpse: Equatable {
    let id: UUID
    let title: String
    let isPinnedMainGoal: Bool
    let state: GoalIntelligenceEngine.GoalHealthState
    let stateTitle: String
    let directActualProgress: Double?
    let expectedProgress: Double?
    let weightedFraction: Double
    let paceSummary: String
    let insufficientDataReason: String?
    let nextMilestoneTitle: String?
    let supportLinkedTasksDone: Int
    let supportLinkedTasksTotal: Int
    let supportHabitsNeedingRecovery: Int
    let pendingLinkedTasks: [DashboardLinkedTaskItem]
    let daysRemaining: Int?
    let isTargetOverdue: Bool
}

/// لمحة النوم والتعافي (تظهر فقط عند توفر بيانات أو جدول نوم).
struct DashboardSleepGlimpse: Equatable {
    let lastNightFormatted: String?
    let weeklyAverageFormatted: String?
    let consistencyPercent: Int?
    let targetDurationFormatted: String
    let isBelowTarget: Bool
}

/// لمحة المالية مع احترام كامل لقفل الخصوصية وإخفاء الأرقام.
struct DashboardFinanceGlimpse: Equatable {
    let isPrivacyLocked: Bool
    let hideAmounts: Bool
    let netCashFlowText: String
    let totalIncomeText: String
    let totalExpensesText: String
    let isPositiveNet: Bool
}

/// اقتراح تأجيل اختياري لختام اليوم (لا ينفذ أي تعديل تلقائي).
struct DashboardDeferralCandidate: Identifiable, Equatable {
    let id: UUID
    let title: String
    let suggestedDay: DayKey
    let reason: String
}

/// فترات اليوم الخمس في الخط الزمني للوحة التحكم.
nonisolated enum DashboardTimelinePeriod: String, CaseIterable, Identifiable, Sendable {
    case morning
    case noon
    case afternoon
    case evening
    case night

    var id: String { rawValue }

    func title(isEnglish: Bool) -> String {
        switch self {
        case .morning:   return isEnglish ? "Morning" : "الصباح"
        case .noon:      return isEnglish ? "Noon" : "الظهر"
        case .afternoon: return isEnglish ? "Afternoon" : "العصر"
        case .evening:   return isEnglish ? "Evening" : "المساء"
        case .night:     return isEnglish ? "Night" : "الليل"
        }
    }

    var systemImage: String {
        switch self {
        case .morning:   return "sunrise.fill"
        case .noon:      return "sun.max.fill"
        case .afternoon: return "sun.haze.fill"
        case .evening:   return "sunset.fill"
        case .night:     return "moon.stars.fill"
        }
    }

    static func forMinute(_ minute: Int) -> DashboardTimelinePeriod {
        let m = ((minute % 1440) + 1440) % 1440
        switch m {
        case 300..<720:   return .morning
        case 720..<900:   return .noon
        case 900..<1080:  return .afternoon
        case 1080..<1320: return .evening
        default:          return .night
        }
    }
}

/// عنصر مجدول بوقت فعلي في الخط الزمني (لا تُخترع أوقات للأنشطة غير المجدولة).
struct DashboardTimelineEntry: Identifiable, Equatable {
    enum Kind: Equatable { case task, habit, planned }
    let id: UUID
    let kind: Kind
    let title: String
    let startMinute: Int
    let endMinute: Int?
    let period: DashboardTimelinePeriod
    let isDone: Bool
    let isNextUpcoming: Bool
    let tint: Color
}

/// حفظ تفضيلات طي وتوسيع فترات الخط الزمني.
nonisolated enum DashboardTimelinePeriodStore {
    static func isCollapsed(_ period: DashboardTimelinePeriod, currentPeriod: DashboardTimelinePeriod, defaults: UserDefaults = .standard) -> Bool {
        if let saved = defaults.string(forKey: AppSettingsKeys.dashboardCollapsedTimelinePeriods) {
            let parts = Set(saved.split(separator: ",").map(String.init))
            if saved.isEmpty { return period != currentPeriod }
            return parts.contains(period.rawValue)
        }
        return period != currentPeriod
    }

    static func setCollapsed(_ period: DashboardTimelinePeriod, collapsed: Bool, currentPeriod: DashboardTimelinePeriod, defaults: UserDefaults = .standard) {
        var current: Set<String>
        if let saved = defaults.string(forKey: AppSettingsKeys.dashboardCollapsedTimelinePeriods) {
            current = Set(saved.split(separator: ",").map(String.init))
        } else {
            current = Set(DashboardTimelinePeriod.allCases.filter { $0 != currentPeriod }.map(\.rawValue))
        }
        if collapsed {
            current.insert(period.rawValue)
        } else {
            current.remove(period.rawValue)
        }
        defaults.set(current.sorted().joined(separator: ","), forKey: AppSettingsKeys.dashboardCollapsedTimelinePeriods)
    }
}

/// نموذج الحالة الكاملة للوحة اليوم — يستهلك مخرجات المحركات الموحدة دون إعادة بناء منطقها.
struct DashboardSnapshot {
    let dayKey: DayKey
    let adaptiveState: DashboardAdaptiveState
    let isBusyDay: Bool
    let workloadLevel: DailyWorkloadLevel

    // تقدم منفصل لكل مجال (لا يجمع العادات والمهام والأهداف في رقم مضلل واحد)
    let habitProgress: DailyProgress
    let taskProgress: DailyProgress
    let plannedProgress: DailyProgress
    let restOrPausedHabitsCount: Int

    // التوصية الأساسية الواحدة (أو nil لحالة محايدة هادئة)
    let primaryRecommendation: UnifiedRecommendation?

    // أهم 5 أولويات لليوم (بدون تكرار عنصر التوصية الأساسية إلا عند الضرورة)
    let topPriorities: [DashboardPriorityItemModel]
    let totalPriorityCandidatesCount: Int

    // الخط الزمني الفعلي لليوم
    let timelineEntries: [DashboardTimelineEntry]
    let currentTimelinePeriod: DashboardTimelinePeriod
    let currentTimeMinutes: Int

    // لمحات المجالات الأخرى
    let goalGlimpse: DashboardGoalGlimpse?
    let activeGoalsCount: Int
    let sleepGlimpse: DashboardSleepGlimpse?
    let financeGlimpse: DashboardFinanceGlimpse

    // تخفيف الحمل في اليوم المزدحم + ختام اليوم
    let rebalanceProposal: RebalanceProposal?
    let deferralCandidates: [DashboardDeferralCandidate]
    let eveningReviewSnapshot: EveningReviewSnapshot?

    // المراجعة الأسبوعية عند استحقاقها
    let shouldShowWeeklyReviewBanner: Bool
    let weeklyReviewSummary: String?

    // الزخم الأسبوعي وإيقاع الـ 7 أيام والمواعيد النهائية (استعادة ميزات لوحة اليوم)
    let avgMomentumScore: Int
    let weeklyRhythm: [DashboardRhythmDay]
    let weeklyCompletionPercent: Int
    let overdueTasksCount: Int
    let upcomingDeadlinesCount: Int
    let upcomingDeadlineTasks: [DashboardDeadlineTask]
}

// MARK: - باني حالة لوحة اليوم (Presentation Adapter)

enum DashboardPresentationBuilder {

    /// يبني لقطة العرض الكاملة للوحة اليوم اعتماداً على `IntelligencePresentationStore` والمحركات القائمة.
    @MainActor
    static func build(
        store: IntelligencePresentationStore,
        habits: [Habit],
        tasks: [DailyTask],
        goals: [Goal],
        goalLinks: [GoalTaskLink],
        taskMetas: [TaskMeta],
        sleepLogs: [SleepLog],
        sleepSchedules: [SleepSchedule],
        financeTransactions: [FinanceTransaction],
        financeCategories: [FinanceCategory],
        financeAccounts: [FinanceAccount],
        financePatternRaw: String,
        priorityPins: DailyPriorityStore.Pins,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> DashboardSnapshot {
        let today = DayKey(date: now, calendar: calendar)
        let isEnglish = AppLanguage.current(defaults: defaults) == .english

        // 1. حالة الفراغ التام
        let currentMinutes = minutesSinceMidnight(for: now, calendar: calendar)
        let currentPeriod = DashboardTimelinePeriod.forMinute(currentMinutes)
        if habits.isEmpty && tasks.isEmpty && goals.isEmpty {
            return DashboardSnapshot(
                dayKey: today,
                adaptiveState: .emptyStart,
                isBusyDay: false,
                workloadLevel: .light,
                habitProgress: DailyProgress(done: 0, total: 0),
                taskProgress: DailyProgress(done: 0, total: 0),
                plannedProgress: DailyProgress(done: 0, total: 0),
                restOrPausedHabitsCount: 0,
                primaryRecommendation: nil,
                topPriorities: [],
                totalPriorityCandidatesCount: 0,
                timelineEntries: [],
                currentTimelinePeriod: currentPeriod,
                currentTimeMinutes: currentMinutes,
                goalGlimpse: nil,
                activeGoalsCount: 0,
                sleepGlimpse: buildSleepGlimpse(logs: sleepLogs, schedules: sleepSchedules, isEnglish: isEnglish),
                financeGlimpse: buildFinanceGlimpse(
                    transactions: financeTransactions,
                    categories: financeCategories,
                    accounts: financeAccounts,
                    patternRaw: financePatternRaw,
                    now: now,
                    defaults: defaults
                ),
                rebalanceProposal: nil,
                deferralCandidates: [],
                eveningReviewSnapshot: EveningReviewStore.snapshot(for: today.rawValue, defaults: defaults),
                shouldShowWeeklyReviewBanner: false,
                weeklyReviewSummary: nil,
                avgMomentumScore: 0,
                weeklyRhythm: [],
                weeklyCompletionPercent: 0,
                overdueTasksCount: 0,
                upcomingDeadlinesCount: 0,
                upcomingDeadlineTasks: []
            )
        }

        // 2. استهلاك IntelligencePresentationStore (بدون تكرار حساب)
        let habitPresentations = store.habitPresentations(
            habits: habits,
            today: today,
            calendar: calendar,
            defaults: defaults,
            now: now
        )
        let dailyPlan = store.dailyPlanPresentation(
            for: today,
            tasks: tasks,
            habits: habits,
            goals: goals,
            links: goalLinks,
            sleepLogs: sleepLogs,
            now: now,
            calendar: calendar,
            defaults: defaults
        )

        let activeGoals = sortedActiveGoals(goals)
        let pinnedGoalID = defaults.string(forKey: AppSettingsKeys.pinnedMainGoalID).flatMap(UUID.init(uuidString:))
        let pinnedGoal = pinnedGoalID.flatMap { id in activeGoals.first(where: { $0.id == id }) }
        let nearestGoal = pinnedGoal ?? activeGoals.first
        let goalPresentation: GoalPresentation? = nearestGoal.map { goal in
            let extended = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
            return store.goalPresentation(
                for: goal,
                allGoals: goals,
                tasks: tasks,
                links: goalLinks,
                habits: habits,
                extended: extended,
                now: now,
                calendar: calendar,
                defaults: defaults
            )
        }

        let restWeekDay = defaults.object(forKey: AppSettingsKeys.weeklyReviewRestWeekday) as? Int ?? 6
        let dismissedWeek = defaults.string(forKey: AppSettingsKeys.weeklyReviewDismissedWeek) ?? ""
        let currentWeekKey = weekKey(for: now, calendar: calendar)
        let isWeeklyReviewDay = calendar.component(.weekday, from: now) == restWeekDay && dismissedWeek != currentWeekKey
        let weeklyReview: WeeklyReviewPresentation? = isWeeklyReviewDay
            ? store.weeklyReviewPresentation(
                weekContaining: now,
                habits: habits,
                tasks: tasks,
                goals: goals,
                links: goalLinks,
                sleepLogs: sleepLogs,
                now: now,
                calendar: calendar,
                defaults: defaults
            )
            : nil

        // 3. تحديد الحالة التكيفية
        let busyKey = defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? ""
        let isExplicitBusy = busyKey == today.rawValue
        let workload = dailyPlan.analysisReport.plan.workload.level
        let isOverloaded = workload == .heavy || workload == .overloaded
        let isBusy = isExplicitBusy || isOverloaded

        let adaptiveState = resolveAdaptiveState(
            hasAnyData: true,
            isBusy: isBusy,
            now: now,
            calendar: calendar,
            sleepSchedules: sleepSchedules,
            defaults: defaults
        )

        // 4. فصل التقدم لكل مجال
        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        let habitProgress = activeHabits.dailyProgress(on: today)
        let restOrPausedCount = activeHabits.filter {
            habitPresentations[$0.id]?.isRestOrPausedToday == true
        }.count
        let rawTaskProgress = tasks.progress(on: today.date(in: calendar.timeZone))
        let taskProgress = DailyProgress(done: rawTaskProgress.done, total: rawTaskProgress.total)
        let plannedItems = dailyPlan.analysisReport.plan.plannedItems
        let plannedProgress = DailyProgress(
            done: plannedItems.filter { $0.completionStatus == .completed }.count,
            total: plannedItems.count
        )

        // 5. اختيار التوصية الأساسية الواحدة عبر RecommendationAggregator
        let primaryRec = selectPrimaryRecommendation(
            today: today,
            dailyPlan: dailyPlan,
            habitPresentations: habitPresentations,
            goalPresentation: goalPresentation,
            weeklyReview: weeklyReview,
            now: now,
            defaults: defaults
        )

        // 6. اختيار أهم 3 أولويات لليوم (مع تجنب تكرار عنصر التوصية الأساسية)
        let (topPriorities, totalCandidates) = selectTopPriorities(
            habits: activeHabits,
            tasks: tasks,
            goals: goals,
            goalLinks: goalLinks,
            taskMetas: taskMetas,
            priorityPins: priorityPins,
            dailyPlan: dailyPlan,
            primaryRecommendationEntityID: primaryRec?.targetEntityID,
            isBusyDay: isBusy,
            today: today,
            calendar: calendar,
            isEnglish: isEnglish
        )

        // 7. اقتراح تخفيف الحمل في اليوم المزدحم (اختياري، بدون تعديل تلقائي)
        let rebalanceProposal: RebalanceProposal? = (adaptiveState == .busyDay)
            ? DailyPlannerEngine.rebalanceDay(
                plan: dailyPlan.analysisReport.plan,
                trigger: isExplicitBusy ? .availableTimeReduced : .activityDelayed,
                fromMinute: minutesSinceMidnight(for: now, calendar: calendar),
                defaults: defaults
            )
            : nil

        // 8. مرشحو التأجيل في ختام اليوم (اختياري، بدون نقل تلقائي)
        let deferralCandidates: [DashboardDeferralCandidate] = (adaptiveState == .endOfDay)
            ? buildDeferralCandidates(
                plan: dailyPlan.analysisReport.plan,
                tasks: tasks,
                calendar: calendar,
                today: today,
                isEnglish: isEnglish
            )
            : []

        // 9. لمحة الهدف والنوم والمالية والإيقاع الأسبوعي والمواعيد النهائية والخط الزمني
        let goalGlimpse = buildGoalGlimpse(
            goal: nearestGoal,
            isPinnedMainGoal: pinnedGoal != nil,
            presentation: goalPresentation,
            tasks: tasks,
            links: goalLinks,
            now: now,
            calendar: calendar,
            isEnglish: isEnglish
        )
        let timelineEntries = buildTimelineEntries(
            plan: dailyPlan.analysisReport.plan,
            tasks: tasks,
            habits: activeHabits,
            today: today,
            currentMinutes: currentMinutes,
            calendar: calendar,
            defaults: defaults
        )
        let sleepGlimpse = buildSleepGlimpse(logs: sleepLogs, schedules: sleepSchedules, isEnglish: isEnglish)
        let financeGlimpse = buildFinanceGlimpse(
            transactions: financeTransactions,
            categories: financeCategories,
            accounts: financeAccounts,
            patternRaw: financePatternRaw,
            now: now,
            defaults: defaults
        )

        let avgMomentum = activeHabits.isEmpty
            ? 0
            : activeHabits.map { HabitSmartEngine.momentumScore(for: $0, endingOn: today) }.reduce(0, +) / activeHabits.count

        let (weeklyRhythm, weeklyPct) = buildWeeklyRhythm(
            habits: activeHabits,
            tasks: tasks,
            today: today,
            calendar: calendar
        )

        let (overdueCount, upcomingCount, upcomingList) = buildDeadlinesSummary(
            tasks: tasks,
            today: today,
            calendar: calendar
        )

        return DashboardSnapshot(
            dayKey: today,
            adaptiveState: adaptiveState,
            isBusyDay: isBusy,
            workloadLevel: workload,
            habitProgress: habitProgress,
            taskProgress: taskProgress,
            plannedProgress: plannedProgress,
            restOrPausedHabitsCount: restOrPausedCount,
            primaryRecommendation: primaryRec,
            topPriorities: topPriorities,
            totalPriorityCandidatesCount: totalCandidates,
            timelineEntries: timelineEntries,
            currentTimelinePeriod: currentPeriod,
            currentTimeMinutes: currentMinutes,
            goalGlimpse: goalGlimpse,
            activeGoalsCount: activeGoals.count,
            sleepGlimpse: sleepGlimpse,
            financeGlimpse: financeGlimpse,
            rebalanceProposal: rebalanceProposal,
            deferralCandidates: deferralCandidates,
            eveningReviewSnapshot: EveningReviewStore.snapshot(for: today.rawValue, defaults: defaults),
            shouldShowWeeklyReviewBanner: isWeeklyReviewDay,
            weeklyReviewSummary: weeklyReview?.achievementSummary,
            avgMomentumScore: avgMomentum,
            weeklyRhythm: weeklyRhythm,
            weeklyCompletionPercent: weeklyPct,
            overdueTasksCount: overdueCount,
            upcomingDeadlinesCount: upcomingCount,
            upcomingDeadlineTasks: upcomingList
        )
    }

    // MARK: - تحديد الحالة التكيفية (Adaptive State Resolution)

    static func resolveAdaptiveState(
        hasAnyData: Bool,
        isBusy: Bool,
        now: Date,
        calendar: Calendar = .gregorian(),
        sleepSchedules: [SleepSchedule] = [],
        defaults: UserDefaults = .standard
    ) -> DashboardAdaptiveState {
        guard hasAnyData else { return .emptyStart }
        if isBusy { return .busyDay }

        let currentMinute = minutesSinceMidnight(for: now, calendar: calendar)
        if isWithinEndOfDayWindow(
            currentMinute: currentMinute,
            now: now,
            calendar: calendar,
            sleepSchedules: sleepSchedules,
            defaults: defaults
        ) {
            return .endOfDay
        }
        return .normalDay
    }

    private static func isWithinEndOfDayWindow(
        currentMinute: Int,
        now: Date,
        calendar: Calendar,
        sleepSchedules: [SleepSchedule],
        defaults: UserDefaults
    ) -> Bool {
        // 1. احترام ساعات الهدوء إذا فعّلها المستخدم
        if defaults.bool(forKey: AppSettingsKeys.quietHoursEnabled) {
            let start = defaults.object(forKey: AppSettingsKeys.quietStartMinutes) as? Int ?? (22 * 60)
            let end = defaults.object(forKey: AppSettingsKeys.quietEndMinutes) as? Int ?? (6 * 60)
            // نافذة ختام اليوم تبدأ قبل بداية الهدوء بساعة على الأقل
            let wrapStart = (start - 60 + 1440) % 1440
            if isMinuteInWrapWindow(currentMinute, start: wrapStart, end: end) {
                return true
            }
        }

        // 2. احترام جدول النوم الفعلي إن وُجد (قبل وقت النوم بساعتين حتى منتصف الليل)
        let weekday = calendar.component(.weekday, from: now)
        if let schedule = sleepSchedules.first(where: { $0.weekday == weekday }) ?? sleepSchedules.first {
            let bedMinutes = schedule.targetBedtimeMinutes
            let wrapStart = max(18 * 60, bedMinutes - 120)
            if currentMinute >= wrapStart {
                return true
            }
        }

        // 3. مسار افتراضي هادئ في المساء المتأخر (بعد 8:00 مساءً) عند عدم ضبط ساعات هدوء أو نوم
        return currentMinute >= 20 * 60
    }

    private static func isMinuteInWrapWindow(_ minute: Int, start: Int, end: Int) -> Bool {
        if start <= end {
            return minute >= start && minute <= end
        } else {
            return minute >= start || minute <= end
        }
    }

    // MARK: - اختيار التوصية الأساسية الواحدة

    static func selectPrimaryRecommendation(
        from candidates: [UnifiedRecommendation],
        today: DayKey,
        validEntityIDs: Set<UUID>? = nil,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> UnifiedRecommendation? {
        RecommendationStateStore.prune(validEntityIDs: validEntityIDs, asOf: now, defaults: defaults)

        let visibleCandidates = candidates.filter { rec in
            !DashboardRecommendationDismissalStore.isDismissed(
                dedupKey: rec.dedupKey,
                on: today,
                defaults: defaults
            ) && !RecommendationStateStore.isHidden(
                rec,
                asOf: now,
                defaults: defaults
            )
        }

        let aggregated = RecommendationAggregator.aggregate(
            visibleCandidates,
            for: .dashboard,
            asOf: now,
            maxCount: 3,
            validEntityIDs: validEntityIDs
        )
        guard let top = aggregated.first,
              top.dataSufficiency != .insufficient,
              top.priority == .primary else {
            return nil
        }
        return top
    }

    private static func selectPrimaryRecommendation(
        today: DayKey,
        dailyPlan: DailyPlanPresentation,
        habitPresentations: [UUID: HabitPresentation],
        goalPresentation: GoalPresentation?,
        weeklyReview: WeeklyReviewPresentation?,
        now: Date,
        defaults: UserDefaults
    ) -> UnifiedRecommendation? {
        var candidates: [UnifiedRecommendation] = []
        candidates.append(contentsOf: dailyPlan.recommendations)
        for habitPres in habitPresentations.values where !habitPres.isRestOrPausedToday {
            candidates.append(contentsOf: habitPres.recommendations)
        }
        if let goalRecs = goalPresentation?.recommendations {
            candidates.append(contentsOf: goalRecs)
        }
        if let reviewRecs = weeklyReview?.recommendations {
            candidates.append(contentsOf: reviewRecs)
        }

        let validEntityIDs = Set(habitPresentations.keys)
            .union(goalPresentation.map { [$0.id] } ?? [])
            .union(dailyPlan.analysisReport.plan.plannedItems.map(\.itemID))

        return selectPrimaryRecommendation(
            from: candidates,
            today: today,
            validEntityIDs: validEntityIDs,
            now: now,
            defaults: defaults
        )
    }

    // MARK: - اختيار أهم 3 أولويات لليوم

    private static func selectTopPriorities(
        habits: [Habit],
        tasks: [DailyTask],
        goals: [Goal],
        goalLinks: [GoalTaskLink],
        taskMetas: [TaskMeta],
        priorityPins: DailyPriorityStore.Pins,
        dailyPlan: DailyPlanPresentation,
        primaryRecommendationEntityID: UUID?,
        isBusyDay: Bool,
        today: DayKey,
        calendar: Calendar,
        isEnglish: Bool
    ) -> ([DashboardPriorityItemModel], Int) {
        let todayDate = today.date(in: calendar.timeZone)
        let taskPriorityByID = Dictionary(
            taskMetas.map { ($0.taskID, $0.priority) },
            uniquingKeysWith: { first, _ in first }
        )

        let focusTasks = tasks.filter { $0.isOverdue(asOf: todayDate, calendar: calendar) || $0.isDue(on: todayDate) }
        let scheduledHabits = habits.filter { $0.isScheduled(on: today) }
        let plannedOrder = Dictionary(
            dailyPlan.analysisReport.plan.plannedItems.enumerated().map { ($1.itemID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var models: [DashboardPriorityItemModel] = []

        for task in focusTasks {
            let isPinned = priorityPins.taskIDs.contains(task.id)
            let explicitPriority = taskPriorityByID[task.id] ?? .none
            let linkedGoal = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)
            let overdue = task.isOverdue(asOf: todayDate, calendar: calendar)
            let subtitle: String? = {
                if overdue { return isEnglish ? "Overdue" : "متأخرة" }
                if let linkedGoal { return linkedGoal.title }
                if explicitPriority != .none { return explicitPriority.title }
                return nil
            }()

            models.append(
                DashboardPriorityItemModel(
                    id: task.id,
                    kind: .task,
                    title: task.title,
                    subtitle: subtitle,
                    isDone: task.isDone,
                    isOverdue: overdue,
                    isPinned: isPinned,
                    streakDays: 0,
                    linkedGoalTitle: linkedGoal?.title,
                    tint: overdue ? AppColors.crimson : AppColors.electricIndigo,
                    systemImage: "checklist"
                )
            )
        }

        for habit in scheduledHabits {
            let isPinned = priorityPins.habitIDs.contains(habit.id)
            let done = habit.isCompleted(on: today)
            let streak = habit.currentStreak(today: today)
            let title = isBusyDay ? habit.minimumText : habit.name
            let subtitle: String? = {
                if isBusyDay && !habit.minimumVersion.isEmpty {
                    return isEnglish ? "Minimum version" : "النسخة المصغّرة"
                }
                if !habit.cue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return habit.cue
                }
                return nil
            }()

            models.append(
                DashboardPriorityItemModel(
                    id: habit.id,
                    kind: .habit,
                    title: title,
                    subtitle: subtitle,
                    isDone: done,
                    isOverdue: false,
                    isPinned: isPinned,
                    streakDays: streak,
                    linkedGoalTitle: nil,
                    tint: habit.color,
                    systemImage: habit.icon
                )
            )
        }

        // ترتيب حتمي: غير المنجز أولاً، ثم المعلّم كأولوية، ثم المتأخر، ثم أولوية المهمة، ثم ترتيب الخطة
        let sorted = models.sorted { lhs, rhs in
            if lhs.isDone != rhs.isDone { return !lhs.isDone }
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            if lhs.isOverdue != rhs.isOverdue { return lhs.isOverdue }
            let lTaskP = lhs.kind == .task ? (taskPriorityByID[lhs.id]?.rawValue ?? 0) : 0
            let rTaskP = rhs.kind == .task ? (taskPriorityByID[rhs.id]?.rawValue ?? 0) : 0
            if lTaskP != rTaskP { return lTaskP > rTaskP }
            let lPlan = plannedOrder[lhs.id] ?? Int.max
            let rPlan = plannedOrder[rhs.id] ?? Int.max
            if lPlan != rPlan { return lPlan < rPlan }
            return lhs.title < rhs.title
        }

        // تجنب تكرار العنصر المعروض في بطاقة التوصية الأساسية ما أمكن
        let nonDuplicate = sorted.filter { $0.id != primaryRecommendationEntityID }
        let finalPool = nonDuplicate.isEmpty ? sorted : nonDuplicate
        let limit = isBusyDay ? 3 : 5
        return (Array(finalPool.prefix(limit)), sorted.count)
    }

    // MARK: - لمحات الهدف والنوم والمالية والخط الزمني

    private static func buildTimelineEntries(
        plan: DailyPlan,
        tasks: [DailyTask],
        habits: [Habit],
        today: DayKey,
        currentMinutes: Int,
        calendar: Calendar,
        defaults: UserDefaults
    ) -> [DashboardTimelineEntry] {
        var entries: [DashboardTimelineEntry] = []
        var seenIDs = Set<UUID>()

        for item in plan.plannedItems {
            guard let start = item.scheduledStartMinute else { continue }
            seenIDs.insert(item.itemID)
            let kind: DashboardTimelineEntry.Kind = {
                switch item.sourceType {
                case .habit: return .habit
                case .task:  return .task
                default:     return .planned
                }
            }()
            let tint: Color = {
                switch kind {
                case .habit:   return DesignTokens.DomainColor.habits.color
                case .task:    return DesignTokens.DomainColor.tasks.color
                case .planned: return DesignTokens.DomainColor.planner.color
                }
            }()
            entries.append(
                DashboardTimelineEntry(
                    id: item.itemID,
                    kind: kind,
                    title: item.title,
                    startMinute: start,
                    endMinute: item.scheduledEndMinute,
                    period: DashboardTimelinePeriod.forMinute(start),
                    isDone: item.completionStatus == .completed,
                    isNextUpcoming: false,
                    tint: tint
                )
            )
        }

        let todayDate = today.date(in: calendar.timeZone)
        for task in tasks where task.isDue(on: todayDate) && !seenIDs.contains(task.id) {
            let meta = TaskPlanMetaStore.load(for: task.id, defaults: defaults)
            guard let start = meta.reminderMinutes else { continue }
            seenIDs.insert(task.id)
            entries.append(
                DashboardTimelineEntry(
                    id: task.id,
                    kind: .task,
                    title: task.title,
                    startMinute: start,
                    endMinute: meta.estimatedMinutes.map { start + $0 },
                    period: DashboardTimelinePeriod.forMinute(start),
                    isDone: task.isDone,
                    isNextUpcoming: false,
                    tint: DesignTokens.DomainColor.tasks.color
                )
            )
        }

        for habit in habits where habit.isScheduled(on: today) && !seenIDs.contains(habit.id) {
            guard let start = habit.reminderMinutes else { continue }
            seenIDs.insert(habit.id)
            entries.append(
                DashboardTimelineEntry(
                    id: habit.id,
                    kind: .habit,
                    title: habit.name,
                    startMinute: start,
                    endMinute: nil,
                    period: DashboardTimelinePeriod.forMinute(start),
                    isDone: habit.isCompleted(on: today),
                    isNextUpcoming: false,
                    tint: habit.color
                )
            )
        }

        var sorted = entries.sorted { $0.startMinute < $1.startMinute }
        if let nextIdx = sorted.firstIndex(where: { !$0.isDone && $0.startMinute >= currentMinutes }) {
            let item = sorted[nextIdx]
            sorted[nextIdx] = DashboardTimelineEntry(
                id: item.id,
                kind: item.kind,
                title: item.title,
                startMinute: item.startMinute,
                endMinute: item.endMinute,
                period: item.period,
                isDone: item.isDone,
                isNextUpcoming: true,
                tint: item.tint
            )
        }
        return sorted
    }

    private static func buildGoalGlimpse(
        goal: Goal?,
        isPinnedMainGoal: Bool,
        presentation: GoalPresentation?,
        tasks: [DailyTask],
        links: [GoalTaskLink],
        now: Date,
        calendar: Calendar,
        isEnglish: Bool
    ) -> DashboardGoalGlimpse? {
        guard let goal, let presentation else { return nil }
        let linked = GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links)
        let todayDate = calendar.startOfDay(for: now)
        let pendingLinked = linked
            .filter { !$0.isDone }
            .sorted { $0.day < $1.day }
            .prefix(3)
            .map {
                DashboardLinkedTaskItem(
                    id: $0.id,
                    title: $0.title,
                    isDone: $0.isDone,
                    isOverdue: $0.isOverdue(asOf: todayDate, calendar: calendar)
                )
            }
        let insufficientReason: String? = presentation.actualProgress == nil
            ? (isEnglish
               ? "Direct measurement data is insufficient — add milestones or progress metrics in Goal details."
               : "بيانات القياس المباشر غير كافية — أضف مراحل أو مقياس تقدّم في تفاصيل الهدف.")
            : nil
        return DashboardGoalGlimpse(
            id: goal.id,
            title: goal.title,
            isPinnedMainGoal: isPinnedMainGoal,
            state: presentation.state,
            stateTitle: presentation.stateTitle,
            directActualProgress: presentation.actualProgress,
            expectedProgress: presentation.expectedProgress,
            weightedFraction: presentation.weightedFraction,
            paceSummary: presentation.paceSummary,
            insufficientDataReason: insufficientReason,
            nextMilestoneTitle: presentation.nextMilestoneTitle,
            supportLinkedTasksDone: linked.filter(\.isDone).count,
            supportLinkedTasksTotal: linked.count,
            supportHabitsNeedingRecovery: presentation.linkedHabitsNeedingRecoveryCount,
            pendingLinkedTasks: pendingLinked,
            daysRemaining: goal.daysUntilTarget(asOf: now),
            isTargetOverdue: goal.isTargetOverdue(asOf: now)
        )
    }

    private static func buildWeeklyRhythm(
        habits: [Habit],
        tasks: [DailyTask],
        today: DayKey,
        calendar: Calendar
    ) -> ([DashboardRhythmDay], Int) {
        let formatter = DateFormatter()
        formatter.locale = AppLocale.current
        formatter.dateFormat = "EEEEE"
        formatter.timeZone = calendar.timeZone

        var days: [DashboardRhythmDay] = []
        var sumRates = 0.0
        for offset in stride(from: -6, through: 0, by: 1) {
            let dk = today.adding(days: offset)
            let date = dk.date(in: calendar.timeZone)
            let hProg = habits.dailyProgress(on: dk)
            let tProg = tasks.progress(on: date)
            let total = hProg.total + tProg.total
            let done = hProg.done + tProg.done
            let rate = total > 0 ? Double(done) / Double(total) : 0
            sumRates += rate
            days.append(
                DashboardRhythmDay(
                    dayKey: dk,
                    shortLabel: formatter.string(from: date),
                    completionRate: rate,
                    isToday: offset == 0
                )
            )
        }
        let avgPct = days.isEmpty ? 0 : Int(((sumRates / Double(days.count)) * 100).rounded())
        return (days, avgPct)
    }

    private static func buildDeadlinesSummary(
        tasks: [DailyTask],
        today: DayKey,
        calendar: Calendar
    ) -> (Int, Int, [DashboardDeadlineTask]) {
        let todayDate = today.date(in: calendar.timeZone)
        let endOfWeek = today.adding(days: 7).date(in: calendar.timeZone)
        let overdue = tasks.filter { !$0.isDone && $0.isOverdue(asOf: todayDate, calendar: calendar) }
        let upcoming = tasks
            .filter {
                !$0.isDone
                    && !$0.isOverdue(asOf: todayDate, calendar: calendar)
                    && !$0.isDue(on: todayDate)
                    && $0.day <= endOfWeek
            }
            .sorted { $0.day < $1.day }

        let combined = (overdue + upcoming).prefix(5).map {
            DashboardDeadlineTask(
                id: $0.id,
                title: $0.title,
                day: $0.day,
                isOverdue: $0.isOverdue(asOf: todayDate, calendar: calendar)
            )
        }
        return (overdue.count, upcoming.count, combined)
    }

    private static func buildSleepGlimpse(
        logs: [SleepLog],
        schedules: [SleepSchedule],
        isEnglish: Bool
    ) -> DashboardSleepGlimpse? {
        guard !logs.isEmpty || !schedules.isEmpty else { return nil }
        let summary = SleepAnalyticsService.summarize(
            logs: logs.map(\.snapshot),
            schedules: schedules.map(\.snapshot)
        )
        let lastNight = logs.first.map {
            SleepCalculationService.formattedDuration($0.durationMinutes, isEnglish: isEnglish)
        }
        let avg = summary.weeklyAverageMinutes.map {
            SleepCalculationService.formattedDuration($0, isEnglish: isEnglish)
        }
        let targetText = SleepCalculationService.formattedDuration(
            summary.targetForTonight.targetDurationMinutes,
            isEnglish: isEnglish
        )
        let isBelow = summary.weeklyAverageMinutes.map {
            $0 < summary.targetForTonight.targetDurationMinutes - 30
        } ?? false

        return DashboardSleepGlimpse(
            lastNightFormatted: lastNight,
            weeklyAverageFormatted: avg,
            consistencyPercent: summary.overallConsistencyPercent,
            targetDurationFormatted: targetText,
            isBelowTarget: isBelow
        )
    }

    private static func buildFinanceGlimpse(
        transactions: [FinanceTransaction],
        categories: [FinanceCategory],
        accounts: [FinanceAccount],
        patternRaw: String,
        now: Date,
        defaults: UserDefaults
    ) -> DashboardFinanceGlimpse {
        let isLocked = defaults.bool(forKey: AppSettingsKeys.financePrivacyLockEnabled)
        let hideAmounts = defaults.bool(forKey: AppSettingsKeys.financeHideAmounts)
        if isLocked || hideAmounts {
            return DashboardFinanceGlimpse(
                isPrivacyLocked: isLocked,
                hideAmounts: hideAmounts,
                netCashFlowText: "••••",
                totalIncomeText: "••••",
                totalExpensesText: "••••",
                isPositiveNet: true
            )
        }

        let savingsIDs = Set(accounts.filter { $0.kind == .savings }.map(\.id))
        let pattern = IncomePattern(rawValue: patternRaw) ?? .variableDaily
        let summary = FinanceAnalyticsEngine.summarizeMonth(
            FinanceMonthKey.from(date: now),
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )

        return DashboardFinanceGlimpse(
            isPrivacyLocked: false,
            hideAmounts: false,
            netCashFlowText: FinanceAnalyticsEngine.formattedAmount(summary.netCashFlow),
            totalIncomeText: FinanceAnalyticsEngine.formattedAmount(summary.confirmedIncome),
            totalExpensesText: FinanceAnalyticsEngine.formattedAmount(summary.totalExpenses),
            isPositiveNet: summary.netCashFlow >= 0
        )
    }

    private static func buildDeferralCandidates(
        plan: DailyPlan,
        tasks: [DailyTask],
        calendar: Calendar,
        today: DayKey,
        isEnglish: Bool
    ) -> [DashboardDeferralCandidate] {
        let tomorrow = today.adding(days: 1)
        let pendingTasks = tasks.filter { !$0.isDone && $0.isDue(on: today.date(in: calendar.timeZone)) }
        return pendingTasks.prefix(3).map { task in
            let plannedMatch = plan.plannedItems.first { $0.itemID == task.id }
            let reason = plannedMatch != nil
                ? (isEnglish ? "Move remaining planned task to tomorrow" : "ترحيل المهمة المخططة المتبقية للغد")
                : (isEnglish ? "Defer gently to tomorrow" : "تأجيل لطيف إلى الغد")
            return DashboardDeferralCandidate(
                id: task.id,
                title: task.title,
                suggestedDay: tomorrow,
                reason: reason
            )
        }
    }

    // MARK: - أدوات مساعدة

    private static func sortedActiveGoals(_ goals: [Goal]) -> [Goal] {
        goals
            .filter { !$0.isCompleted }
            .sorted { lhs, rhs in
                switch (lhs.targetDate, rhs.targetDate) {
                case let (left?, right?):
                    if left != right { return left < right }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private static func minutesSinceMidnight(for date: Date, calendar: Calendar) -> Int {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    private static func weekKey(for date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", comps.yearForWeekOfYear ?? 2026, comps.weekOfYear ?? 1)
    }
}
