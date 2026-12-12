import Foundation
import Observation

// MARK: - نماذج العرض الخفيفة (Phase 3H — Presentation Readiness)

/// نموذج عرض خفيف للعادة يجمع الحالة الموحدة والتعافي والتوصيات دون تمرير منطق الحساب إلى الـ View.
struct HabitPresentation: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let state: HabitGuidanceState
    let stateTitle: String
    let isRestOrPausedToday: Bool
    let isFlexibleWeekly: Bool
    let adherence14DaysPercent: Int
    let currentStreak: Int
    let minimumVersionText: String?
    let recoverySummary: String?
    let primaryRecommendation: UnifiedRecommendation?
    let recommendations: [UnifiedRecommendation]
    let hasSufficientData: Bool

    init(from snapshot: HabitGuidanceSnapshot) {
        self.id = snapshot.habitID
        self.title = snapshot.habitName
        self.state = snapshot.state
        self.stateTitle = snapshot.state.title
        self.isRestOrPausedToday = snapshot.isRestOrPausedToday
        self.isFlexibleWeekly = snapshot.isFlexibleWeekly
        self.adherence14DaysPercent = Int((snapshot.smartReport.consistency.rate14Days * 100).rounded())
        self.currentStreak = snapshot.smartReport.maturity.currentStreak
        self.minimumVersionText = snapshot.minimumVersionText
        self.recoverySummary = snapshot.isRestOrPausedToday ? nil : snapshot.recoveryReport.summaryText
        self.primaryRecommendation = snapshot.recommendations.first
        self.recommendations = snapshot.recommendations
        self.hasSufficientData = snapshot.recoveryReport.metrics.hasSufficientData
    }
}

/// نموذج عرض خفيف للهدف يفصل بين التقدم الفعلي والتقدم المتوقع زمنياً.
struct GoalPresentation: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let state: GoalIntelligenceEngine.GoalHealthState
    let stateTitle: String
    let measurementKindTitle: String
    let actualProgress: Double?
    let expectedProgress: Double?
    let weightedFraction: Double
    let paceSummary: String
    let nextMilestoneTitle: String?
    let overdueTasksCount: Int
    let linkedHabitsNeedingRecoveryCount: Int
    let recommendations: [UnifiedRecommendation]
    let hasSufficientData: Bool
}

/// نموذج عرض خفيف لخطة اليوم يجمع الخطة الكلاسيكية وتحليل Phase 1D والتوصيات الموحدة.
struct DailyPlanPresentation: Equatable, Sendable {
    let dayKey: DayKey
    let dayPlanSummary: DayPlanSummary
    let analysisReport: DayAnalysisReport
    let workloadTitle: String
    let workloadSummary: String
    let nextBestActionTitle: String
    let nextBestActionReason: String
    let highlightedGoalIDs: [UUID]
    let recommendations: [UnifiedRecommendation]
    let hasSufficientData: Bool
}

/// نموذج عرض خفيف للمراجعة الأسبوعية الذكية مع المقارنة والتوصيات الموحدة.
struct WeeklyReviewPresentation: Equatable, Sendable {
    let report: WeeklyReviewEngine.WeeklyReviewReport
    let achievementSummary: String
    let comparisonSummary: String?
    let primaryInsight: String?
    let recommendations: [UnifiedRecommendation]
    let hasSufficientData: Bool
}

// MARK: - مخزن العرض الموحد (Cached Presentation Store)

/// مخزن خفيف `@Observable @MainActor` يربط محركات الذكاء بطبقة العرض:
/// - يمنع إعادة تشغيل المحركات الثقيلة داخل `View.body` عند كل إعادة رسم.
/// - يعتمد على بصمة مدخلات خفيفة (Signature) لإبطال الكاش تلقائياً عند تغيّر البيانات.
/// - لا يخزن بيانات دائمة موازية ولا يعدّل أي مصدر حقيقة.
@Observable
@MainActor
final class IntelligencePresentationStore {

    private(set) var cachedHabits: [UUID: HabitPresentation] = [:]
    private(set) var cachedGoals: [UUID: GoalPresentation] = [:]
    private(set) var cachedDailyPlan: DailyPlanPresentation?
    private(set) var cachedWeeklyReview: WeeklyReviewPresentation?

    private var habitSignature: String?
    private var goalSignatures: [UUID: String] = [:]
    private var dailyPlanSignature: String?
    private var weeklyReviewSignature: String?

    /// يبطل جميع اللقطات المخزنة مؤقتاً (مثلاً عند تسجيل نشاط جديد أو استعادة نسخة احتياطية).
    func invalidateAll() {
        cachedHabits.removeAll()
        cachedGoals.removeAll()
        cachedDailyPlan = nil
        cachedWeeklyReview = nil
        habitSignature = nil
        goalSignatures.removeAll()
        dailyPlanSignature = nil
        weeklyReviewSignature = nil
    }

    /// يعيد لقطات العادات والتعافي الموحدة (ويعيد استخدام الكاش عند تطابق البصمة).
    @discardableResult
    func habitPresentations(
        habits: [Habit],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> [UUID: HabitPresentation] {
        let sig = makeHabitSignature(habits: habits, today: today, defaults: defaults)
        if sig == habitSignature, !cachedHabits.isEmpty {
            return cachedHabits
        }

        let snapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: habits,
            today: today,
            calendar: calendar,
            defaults: defaults,
            now: now
        )
        let presentations = snapshots.mapValues { HabitPresentation(from: $0) }
        cachedHabits = presentations
        habitSignature = sig
        return presentations
    }

    /// يعيد نموذج العرض الموحد لهدف واحد.
    @discardableResult
    func goalPresentation(
        for goal: Goal,
        allGoals: [Goal],
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        extended: GoalExtendedData,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> GoalPresentation {
        // تنظيف الأهداف المحذوفة أو المؤرشفة من الكاش فوراً
        let activeGoalIDs = Set(allGoals.map(\.id))
        if !cachedGoals.isEmpty {
            cachedGoals = cachedGoals.filter { activeGoalIDs.contains($0.key) }
            goalSignatures = goalSignatures.filter { activeGoalIDs.contains($0.key) }
        }

        let todayKey = DayKey(date: now, calendar: calendar)
        let sig = makeGoalSignature(
            goal: goal,
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended,
            today: todayKey,
            defaults: defaults
        )
        if goalSignatures[goal.id] == sig, let cached = cachedGoals[goal.id] {
            return cached
        }

        let snapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: habits,
            today: todayKey,
            calendar: calendar,
            defaults: defaults,
            now: now
        )
        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            allGoals: allGoals,
            tasks: tasks,
            links: links,
            habits: habits,
            habitSnapshots: snapshots,
            extended: extended,
            now: now,
            calendar: calendar,
            defaults: defaults
        )
        let forecast = GoalIntelligenceEngine.forecast(
            for: goal,
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended,
            now: now,
            calendar: calendar,
            defaults: defaults
        )
        let unifiedRecs = GoalIntelligenceEngine.unifiedRecommendations(
            from: report,
            observedAt: now,
            calendar: calendar
        )

        let presentation = GoalPresentation(
            id: goal.id,
            title: goal.title,
            state: report.state,
            stateTitle: report.state.title,
            measurementKindTitle: report.measurementKind.title,
            actualProgress: report.actualProgress,
            expectedProgress: report.expectedProgress,
            weightedFraction: forecast.weightedFraction,
            paceSummary: forecast.summaryText,
            nextMilestoneTitle: report.nextMilestone?.title,
            overdueTasksCount: report.overdueTasks.count,
            linkedHabitsNeedingRecoveryCount: report.habitSummary.habitsNeedingRecoveryCount,
            recommendations: unifiedRecs,
            hasSufficientData: report.hasSufficientData
        )
        cachedGoals[goal.id] = presentation
        goalSignatures[goal.id] = sig
        return presentation
    }

    /// يعيد نموذج العرض الموحد لخطة اليوم (مع كاش يعتمد على اليوم وحالة المهام والعادات والأهداف).
    @discardableResult
    func dailyPlanPresentation(
        for day: DayKey,
        tasks: [DailyTask],
        habits: [Habit],
        goals: [Goal],
        links: [GoalTaskLink],
        sleepLogs: [SleepLog] = [],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> DailyPlanPresentation {
        let sig = makeDailyPlanSignature(
            day: day,
            tasks: tasks,
            habits: habits,
            goals: goals,
            sleepLogs: sleepLogs,
            defaults: defaults
        )
        if sig == dailyPlanSignature, let cached = cachedDailyPlan {
            return cached
        }

        let summary = DailyPlannerEngine.buildDayPlan(
            for: day,
            tasks: tasks,
            habits: habits,
            defaults: defaults,
            calendar: calendar
        )
        let analysis = DailyPlannerEngine.analyzeDay(
            for: day,
            tasks: tasks,
            habits: habits,
            goals: goals,
            links: links,
            sleepLogs: sleepLogs,
            now: now,
            calendar: calendar,
            defaults: defaults
        )
        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        let snapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: activeHabits,
            today: day,
            calendar: calendar,
            defaults: defaults,
            now: now
        )
        let unifiedRecs = DailyPlannerEngine.unifiedRecommendations(
            from: analysis,
            habitSnapshots: snapshots,
            observedAt: now,
            calendar: calendar
        )

        let presentation = DailyPlanPresentation(
            dayKey: day,
            dayPlanSummary: summary,
            analysisReport: analysis,
            workloadTitle: analysis.plan.workload.level.title,
            workloadSummary: analysis.plan.workload.summaryText,
            nextBestActionTitle: analysis.nextBestAction.title,
            nextBestActionReason: analysis.nextBestAction.reason,
            highlightedGoalIDs: analysis.plan.highlightedGoalIDs,
            recommendations: unifiedRecs,
            hasSufficientData: analysis.hasSufficientData
        )
        cachedDailyPlan = presentation
        dailyPlanSignature = sig
        return presentation
    }

    /// يعيد نموذج العرض الموحد للمراجعة الأسبوعية الذكية.
    @discardableResult
    func weeklyReviewPresentation(
        weekContaining date: Date = .now,
        habits: [Habit],
        tasks: [DailyTask],
        goals: [Goal],
        links: [GoalTaskLink],
        sleepLogs: [SleepLog],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> WeeklyReviewPresentation {
        let targetDay = DayKey(date: date, calendar: calendar)
        let habitLogs = habits.reduce(0) { $0 + $1.logs.count }
        let completedGoals = goals.filter(\.isCompleted).count
        let sig = "\(targetDay.rawValue)|h:\(habits.count):\(habitLogs)|t:\(tasks.filter(\.isDone).count)/\(tasks.count)|g:\(goals.count):\(completedGoals)|l:\(links.count)|s:\(sleepLogs.count)"
        if sig == weeklyReviewSignature, let cached = cachedWeeklyReview {
            return cached
        }

        let report = WeeklyReviewEngine.analyze(
            weekContaining: date,
            habits: habits,
            tasks: tasks,
            goals: goals,
            links: links,
            sleepLogs: sleepLogs,
            now: now,
            calendar: calendar,
            defaults: defaults
        )
        let unifiedRecs = WeeklyReviewEngine.unifiedRecommendations(
            from: report,
            observedAt: now,
            calendar: calendar
        )

        let presentation = WeeklyReviewPresentation(
            report: report,
            achievementSummary: report.overview.achievementSummary,
            comparisonSummary: report.comparison?.isComparable == true ? report.comparison?.summaryText : report.comparison?.incomparabilityReason,
            primaryInsight: report.insights.bestProgress ?? report.insights.biggestVisibleBlocker,
            recommendations: unifiedRecs,
            hasSufficientData: report.hasSufficientData
        )
        cachedWeeklyReview = presentation
        weeklyReviewSignature = sig
        return presentation
    }

    // MARK: - بصمات الإبطال الخفيفة

    private func makeHabitSignature(habits: [Habit], today: DayKey, defaults: UserDefaults) -> String {
        var logCount = 0
        var completedToday = 0
        var pausedToday = 0
        var archivedCount = 0
        var reminderChecksum = 0
        var cueAndMinCount = 0
        for habit in habits {
            logCount += habit.logs.count
            if habit.isCompleted(on: today) { completedToday += 1 }
            if habit.isPaused(on: today) { pausedToday += 1 }
            if HabitManagementPersistence.isArchived(habit.id, defaults: defaults) { archivedCount += 1 }
            reminderChecksum = reminderChecksum &+ (habit.reminderMinutes ?? -1)
            if !habit.cue.isEmpty { cueAndMinCount += 1 }
            if !habit.minimumVersion.isEmpty { cueAndMinCount += 1 }
        }
        return "\(today.rawValue)|\(habits.count)|\(logCount)|\(completedToday)|p:\(pausedToday)|a:\(archivedCount)|r:\(reminderChecksum)|cm:\(cueAndMinCount)"
    }

    private func makeGoalSignature(
        goal: Goal,
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        extended: GoalExtendedData,
        today: DayKey,
        defaults: UserDefaults
    ) -> String {
        let linkedCount = links.filter { $0.goalID == goal.id }.count
        let doneTasks = tasks.filter(\.isDone).count
        let doneMilestones = extended.milestones.filter(\.isCompleted).count
        let targetVal = extended.target?.currentValue ?? -1
        let targetGoal = extended.target?.targetValue ?? -1
        let targetDateEpoch = Int(goal.targetDate?.timeIntervalSince1970 ?? -1)
        let habitLogs = habits.reduce(0) { $0 + $1.logs.count }
        let archivedHabits = habits.filter { HabitManagementPersistence.isArchived($0.id, defaults: defaults) }.count
        return "\(today.rawValue)|\(goal.id.uuidString)|\(goal.title)|\(targetDateEpoch)|\(goal.isCompleted)|\(goal.isPaused)|\(goal.isArchived)|\(linkedCount)|\(tasks.count):\(doneTasks)|\(extended.milestones.count):\(doneMilestones)|\(targetVal):\(targetGoal)|\(habitLogs):\(archivedHabits)"
    }

    private func makeDailyPlanSignature(
        day: DayKey,
        tasks: [DailyTask],
        habits: [Habit],
        goals: [Goal],
        sleepLogs: [SleepLog],
        defaults: UserDefaults
    ) -> String {
        let busyKey = defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? ""
        let quietEnabled = defaults.bool(forKey: AppSettingsKeys.quietHoursEnabled)
        let doneTasks = tasks.filter(\.isDone).count
        var taskScheduleChecksum = 0
        for task in tasks {
            let meta = TaskPlanMetaStore.load(for: task.id, defaults: defaults)
            taskScheduleChecksum = taskScheduleChecksum &+ ((meta.reminderMinutes ?? -1) * 31) &+ (meta.estimatedMinutes ?? 0)
        }
        let habitLogs = habits.reduce(0) { $0 + $1.logs.count }
        let habitScheduleChecksum = habits.reduce(0) { acc, h in
            acc &+ (h.reminderMinutes ?? -1) &+ (h.isPaused(on: day) ? 7 : 0) &+ (HabitManagementPersistence.isArchived(h.id, defaults: defaults) ? 13 : 0)
        }
        let pinsCount = defaults.data(forKey: DailyPriorityStore.storageKey)?.count ?? 0
        return "\(day.rawValue)|\(tasks.count):\(doneTasks):\(taskScheduleChecksum)|\(habits.count):\(habitLogs):\(habitScheduleChecksum)|\(goals.count)|s:\(sleepLogs.count)|\(busyKey)|q:\(quietEnabled)|p:\(pinsCount)"
    }
}
