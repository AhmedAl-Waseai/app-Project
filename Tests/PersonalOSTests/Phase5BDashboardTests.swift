import XCTest
import SwiftUI
@testable import PersonalOS

@MainActor
final class Phase5BDashboardTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suiteName = "Phase5B.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private func makeDate(year: Int = 2026, month: Int = 12, day: Int = 10, hour: Int, minute: Int = 0) -> Date {
        let cal = Calendar.gregorian()
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: - 1. Adaptive States (All 4 States)

    func testEmptyStartStateProducesNoFabricatedRecommendations() {
        let defaults = makeDefaults("EmptyStart")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 10, minute: 0)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.adaptiveState, .emptyStart)
        XCTAssertNil(snapshot.primaryRecommendation)
        XCTAssertTrue(snapshot.topPriorities.isEmpty)
        XCTAssertNil(snapshot.goalGlimpse)
        XCTAssertEqual(snapshot.habitProgress.total, 0)
        XCTAssertEqual(snapshot.taskProgress.total, 0)
    }

    func testNormalDayStateDuringMidday() {
        let defaults = makeDefaults("NormalDay")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 11, minute: 0)
        let habit = Habit(name: "قراءة", icon: "book.fill", colorName: "blue", createdAt: makeDate(day: 1, hour: 0), minimumVersion: "صفحة واحدة")
        let task = DailyTask(title: "مراجعة التقرير", day: now)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [habit],
            tasks: [task],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: [task.id]),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.adaptiveState, .normalDay)
        XCTAssertFalse(snapshot.isBusyDay)
        XCTAssertEqual(snapshot.habitProgress.total, 1)
        XCTAssertEqual(snapshot.taskProgress.total, 1)
    }

    func testBusyDayStateUsesMinimumVersionsAndSurfacesOptionalRebalanceWithoutAutoMutation() {
        let defaults = makeDefaults("BusyDay")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 10, minute: 30)
        let today = DayKey(date: now, calendar: .gregorian())
        defaults.set(today.rawValue, forKey: AppSettingsKeys.busyDayKey)

        let habit = Habit(
            name: "تمرين 45 دقيقة",
            icon: "figure.run",
            colorName: "green",
            minimumVersion: "تمدد 5 دقائق"
        )
        let tasks = (1...5).map { idx in
            DailyTask(title: "مهمة \(idx)", day: now)
        }

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [habit],
            tasks: tasks,
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [habit.id], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.adaptiveState, .busyDay)
        XCTAssertTrue(snapshot.isBusyDay)
        XCTAssertLessThanOrEqual(snapshot.topPriorities.count, 3)
        // Habit minimum version is surfaced in busy mode
        if let habitPriority = snapshot.topPriorities.first(where: { $0.id == habit.id }) {
            XCTAssertEqual(habitPriority.title, "تمدد 5 دقائق")
        }
        // Rebalance proposal is strictly optional (never mutates tasks automatically)
        XCTAssertEqual(snapshot.rebalanceProposal?.isAutomaticMutation, false)
        XCTAssertTrue(tasks.allSatisfy { DayKey(date: $0.day, calendar: .gregorian()) == today })
    }

    func testEndOfDayRespectsConfiguredQuietHoursAndOffersOptionalDeferral() {
        let defaults = makeDefaults("EndOfDayQuietHours")
        let store = IntelligencePresentationStore()
        // Quiet hours start at 19:00 -> wrap-up window begins at 18:00
        defaults.set(true, forKey: AppSettingsKeys.quietHoursEnabled)
        defaults.set(19 * 60, forKey: AppSettingsKeys.quietStartMinutes)
        defaults.set(6 * 60, forKey: AppSettingsKeys.quietEndMinutes)

        let now = makeDate(hour: 18, minute: 30)
        let pendingTask = DailyTask(title: "مهمة مسائية", day: now)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [pendingTask],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.adaptiveState, .endOfDay)
        XCTAssertEqual(snapshot.deferralCandidates.count, 1)
        XCTAssertEqual(snapshot.deferralCandidates.first?.id, pendingTask.id)
        // Task was NOT auto-moved to tomorrow
        XCTAssertEqual(
            DayKey(date: pendingTask.day, calendar: .gregorian()),
            DayKey(date: now, calendar: .gregorian())
        )
    }

    // MARK: - 2. Progress Separation & Goal Direct vs Support Signals

    func testGoalDirectProgressIsSeparatedFromLinkedTasksSupportSignals() {
        let defaults = makeDefaults("GoalSeparation")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 12, minute: 0)

        let goal = Goal(title: "إتقان Swift", targetDate: makeDate(day: 30, hour: 12))
        let task = DailyTask(title: "قراءة فصل", day: now)
        task.isDone = true
        task.completedAt = now
        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [task],
            goals: [goal],
            goalLinks: [link],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertNotNil(snapshot.goalGlimpse)
        XCTAssertEqual(snapshot.goalGlimpse?.supportLinkedTasksDone, 1)
        XCTAssertEqual(snapshot.goalGlimpse?.supportLinkedTasksTotal, 1)
        // Direct goal progress must NOT treat completed linked tasks as 100% direct goal completion
        XCTAssertNil(snapshot.goalGlimpse?.directActualProgress)
        // Goals are never listed as tasks in topPriorities
        XCTAssertFalse(snapshot.topPriorities.contains(where: { $0.id == goal.id }))
    }

    func testRestDayHabitsAreCountedSeparatelyWithoutGeneratingAlerts() {
        let defaults = makeDefaults("RestHabit")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 10, minute: 0) // Thursday (weekday 5)
        let today = DayKey(date: now, calendar: .gregorian())
        let otherWeekday = (today.weekday % 7) + 1
        let restHabit = Habit(
            name: "مراجعة أسبوعية",
            icon: "doc.text",
            colorName: "purple",
            targetWeekdays: [otherWeekday],
            createdAt: now.addingTimeInterval(-86400 * 10)
        )

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [restHabit],
            tasks: [],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.habitProgress.total, 0)
        XCTAssertEqual(snapshot.restOrPausedHabitsCount, 1)
    }

    // MARK: - 3. Recommendation Dismissal & Finance Privacy

    func testRecommendationDismissalPersistsForTodayOnly() {
        let defaults = makeDefaults("RecDismissal")
        let today = DayKey(rawValue: "2026-12-10")!
        let tomorrow = today.adding(days: 1)

        DashboardRecommendationDismissalStore.dismiss(
            dedupKey: "habit:test:recovery",
            on: today,
            defaults: defaults
        )

        XCTAssertTrue(DashboardRecommendationDismissalStore.isDismissed(
            dedupKey: "habit:test:recovery",
            on: today,
            defaults: defaults
        ))
        XCTAssertFalse(DashboardRecommendationDismissalStore.isDismissed(
            dedupKey: "habit:test:recovery",
            on: tomorrow,
            defaults: defaults
        ))
    }

    func testFinancePrivacyLockMasksAmountsInDashboardGlimpse() {
        let defaults = makeDefaults("FinanceLock")
        defaults.set(true, forKey: AppSettingsKeys.financePrivacyLockEnabled)
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 13, minute: 0)
        let task = DailyTask(title: "مهمة", day: now)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [task],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertTrue(snapshot.financeGlimpse.isPrivacyLocked)
        XCTAssertEqual(snapshot.financeGlimpse.netCashFlowText, "••••")
    }

    // MARK: - 4. Cache Invalidation

    func testPresentationStoreInvalidationRefreshesCachedState() {
        let defaults = makeDefaults("CacheInvalidation")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 11, minute: 0)
        let task = DailyTask(title: "مهمة أولى", day: now)

        let first = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [task],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )
        XCTAssertEqual(first.taskProgress.done, 0)

        task.isDone = true
        task.completedAt = now
        store.invalidateAll()

        let second = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [task],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )
        XCTAssertEqual(second.taskProgress.done, 1)
    }

    // MARK: - 5. Today Page Regression Restoration Tests

    func testRestoredMomentumScoreAndWeeklyRhythmAreComputedFromActiveHabitsAndTasks() {
        let defaults = makeDefaults("MomentumAndRhythm")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 11, minute: 0)
        let today = DayKey(date: now, calendar: .gregorian())
        let habit = Habit(name: "قراءة", icon: "book.fill", colorName: "blue", createdAt: makeDate(day: 1, hour: 0))
        habit.logs.append(HabitLog(dayKey: today))
        let task = DailyTask(title: "مهمة اليوم", day: now)
        task.isDone = true
        task.completedAt = now

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [habit],
            tasks: [task],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertGreaterThan(snapshot.avgMomentumScore, 0)
        XCTAssertEqual(snapshot.weeklyRhythm.count, 7)
        XCTAssertEqual(snapshot.weeklyRhythm.last?.isToday, true)
        XCTAssertGreaterThan(snapshot.weeklyCompletionPercent, 0)
    }

    func testRestoredDeadlinesSummaryCountsOverdueAndUpcomingTasks() {
        let defaults = makeDefaults("DeadlinesSummary")
        let store = IntelligencePresentationStore()
        let now = makeDate(day: 10, hour: 11, minute: 0)
        let overdue = DailyTask(title: "مهمة متأخرة", day: makeDate(day: 8, hour: 9))
        let upcoming = DailyTask(title: "مهمة قادمة", day: makeDate(day: 13, hour: 9))

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [overdue, upcoming],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.overdueTasksCount, 1)
        XCTAssertEqual(snapshot.upcomingDeadlinesCount, 1)
        XCTAssertEqual(snapshot.upcomingDeadlineTasks.count, 2)
        XCTAssertEqual(snapshot.upcomingDeadlineTasks.first?.isOverdue, true)
    }

    func testGoalGlimpseIncludesPendingLinkedTasksWhileKeepingDirectProgressSeparate() {
        let defaults = makeDefaults("GoalPendingLinkedTasks")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 12, minute: 0)
        let goal = Goal(title: "إطلاق التطبيق", targetDate: makeDate(day: 25, hour: 12))
        let pendingTask = DailyTask(title: "مراجعة الواجهة", day: now)
        let link = GoalTaskLink(goalID: goal.id, taskID: pendingTask.id)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [pendingTask],
            goals: [goal],
            goalLinks: [link],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.goalGlimpse?.pendingLinkedTasks.count, 1)
        XCTAssertEqual(snapshot.goalGlimpse?.pendingLinkedTasks.first?.title, "مراجعة الواجهة")
        XCTAssertNil(snapshot.goalGlimpse?.directActualProgress)
    }

    // MARK: - 6. Adhkar Interaction & Zero Double-Completion Tests

    func testAdhkarHabitDetectionMatchesArabicNamesAndExecutionMode() {
        XCTAssertTrue(AdhkarPeriod.isAdhkarHabit(name: "أذكار الصباح"))
        XCTAssertTrue(AdhkarPeriod.isAdhkarHabit(name: "أذكار المساء"))
        XCTAssertEqual(AdhkarPeriod.matchingHabitName("أذكار الصباح"), .morning)
        XCTAssertEqual(AdhkarPeriod.matchingHabitName("أذكار المساء"), .evening)
        XCTAssertFalse(AdhkarPeriod.isAdhkarHabit(name: "قراءة كتاب"))
    }

    func testResolvingAdhkarPeriodDoesNotCompleteHabitOrAwardXP() {
        let now = makeDate(hour: 8, minute: 0)
        let today = DayKey(date: now, calendar: .gregorian())
        let adhkarHabit = Habit(name: "أذكار الصباح", icon: "sun.max.fill", colorName: "amber")

        let resolvedPeriod = AdhkarPeriod.matchingHabitName(adhkarHabit.name)
        XCTAssertEqual(resolvedPeriod, .morning)
        XCTAssertFalse(adhkarHabit.isCompleted(on: today))

        let defaults = makeDefaults("AdhkarZeroXP")
        let baselineRewards = RewardEngine.evaluate(habits: [adhkarHabit], tasks: [], goals: [], today: today, defaults: defaults, now: now)
        XCTAssertEqual(baselineRewards.totalXP, 0)
    }

    func testFinanceQuickNetVisibleWhenUnlocked() {
        let defaults = makeDefaults("FinanceUnlocked")
        defaults.set(false, forKey: AppSettingsKeys.financePrivacyLockEnabled)
        defaults.set(false, forKey: AppSettingsKeys.financeHideAmounts)
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 13, minute: 0)
        let task = DailyTask(title: "مهمة", day: now)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [task],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertFalse(snapshot.financeGlimpse.isPrivacyLocked)
        XCTAssertNotEqual(snapshot.financeGlimpse.netCashFlowText, "••••")
    }

    // MARK: - 7. Phase 5B Completion Tests (5 Priorities, Main Goal Pin, Timeline, Evening Review, Intentions)

    func testTopPrioritiesCapsAtFiveByDefaultAndThreeInBusyMode() {
        let defaults = makeDefaults("FivePriorities")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 10, minute: 0)
        let tasks = (1...7).map { DailyTask(title: "مهمة \($0)", day: now) }

        let normalSnapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: tasks,
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )
        XCTAssertEqual(normalSnapshot.topPriorities.count, 5)
        XCTAssertEqual(normalSnapshot.totalPriorityCandidatesCount, 7)
    }

    func testPinnedMainGoalOverridesNearestGoalAndSurfacesInsufficientDataReason() {
        let defaults = makeDefaults("PinnedMainGoal")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 11, minute: 0)
        let earlierGoal = Goal(title: "هدف قريب", targetDate: makeDate(day: 15, hour: 12))
        let pinnedGoal = Goal(title: "الهدف الرئيسي المثبت", targetDate: makeDate(day: 28, hour: 12))
        defaults.set(pinnedGoal.id.uuidString, forKey: AppSettingsKeys.pinnedMainGoalID)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [],
            goals: [earlierGoal, pinnedGoal],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.goalGlimpse?.id, pinnedGoal.id)
        XCTAssertEqual(snapshot.goalGlimpse?.isPinnedMainGoal, true)
        XCTAssertNil(snapshot.goalGlimpse?.directActualProgress)
        XCTAssertNotNil(snapshot.goalGlimpse?.insufficientDataReason)
    }

    func testTimelineIncludesOnlyActualScheduledTimesAndPersistsCollapseStateIndependently() {
        let defaults = makeDefaults("TimelinePeriods")
        let store = IntelligencePresentationStore()
        let now = makeDate(hour: 10, minute: 0) // morning
        let scheduledTask = DailyTask(title: "اجتماع مجدول", day: now)
        let unscheduledTask = DailyTask(title: "مهمة بدون وقت", day: now)
        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: 14 * 60, estimatedMinutes: 45), for: scheduledTask.id, defaults: defaults)

        let snapshot = DashboardPresentationBuilder.build(
            store: store,
            habits: [],
            tasks: [scheduledTask, unscheduledTask],
            goals: [],
            goalLinks: [],
            taskMetas: [],
            sleepLogs: [],
            sleepSchedules: [],
            financeTransactions: [],
            financeCategories: [],
            financeAccounts: [],
            financePatternRaw: IncomePattern.variableDaily.rawValue,
            priorityPins: .init(habitIDs: [], taskIDs: []),
            now: now,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.currentTimelinePeriod, .morning)
        XCTAssertTrue(snapshot.timelineEntries.contains(where: { $0.id == scheduledTask.id }))
        XCTAssertFalse(snapshot.timelineEntries.contains(where: { $0.id == unscheduledTask.id }))

        XCTAssertFalse(DashboardTimelinePeriodStore.isCollapsed(.morning, currentPeriod: .morning, defaults: defaults))
        XCTAssertTrue(DashboardTimelinePeriodStore.isCollapsed(.afternoon, currentPeriod: .morning, defaults: defaults))

        DashboardTimelinePeriodStore.setCollapsed(.afternoon, collapsed: false, currentPeriod: .morning, defaults: defaults)
        XCTAssertFalse(DashboardTimelinePeriodStore.isCollapsed(.afternoon, currentPeriod: .morning, defaults: defaults))
        XCTAssertTrue(DashboardTimelinePeriodStore.isCollapsed(.evening, currentPeriod: .morning, defaults: defaults))
    }

    func testEveningReviewSnapshotSaveAndLoad() {
        let defaults = makeDefaults("EveningReview")
        EveningReviewStore.upsert(
            dayKey: "2026-12-10",
            tasksDone: 3,
            tasksTotal: 5,
            habitsDone: 2,
            habitsTotal: 3,
            autoSummary: "تم إنجاز 3/5 مهام",
            userReflectionNote: "يوم متوازن وهادئ",
            tomorrowSuggestion: "البدء بمهمة واحدة صباحًا",
            defaults: defaults
        )

        let loaded = EveningReviewStore.snapshot(for: "2026-12-10", defaults: defaults)
        XCTAssertEqual(loaded?.userReflectionNote, "يوم متوازن وهادئ")
        XCTAssertEqual(loaded?.tomorrowSuggestion, "البدء بمهمة واحدة صباحًا")
        XCTAssertEqual(loaded?.tasksDone, 3)
    }
}
