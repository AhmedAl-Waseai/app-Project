import XCTest
import SwiftData
@testable import PersonalOS

/// D3-B: Advanced macOS Productivity tests covering Daily Planner Drag & Drop,
/// Table Views (Tasks, Goals, Habits), Multiwindow isolation, and Command Palette integration.
@MainActor
final class D3BProductivityTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "D3B.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    // MARK: - Track 1: Daily Planner Drag & Drop

    func testPlannerDragPayloadRoundtripPreservesUnknownDuration() {
        let payload = PlannerDragPayload(
            entityID: UUID(),
            kind: .task,
            title: "كتابة الخطة",
            knownDurationMinutes: nil,
            currentStartMinute: 9 * 60,
            isDone: false
        )

        let encoded = payload.encodedString
        XCTAssertTrue(encoded.hasPrefix(PlannerDragPayload.wirePrefix))

        let decoded = PlannerDragPayload.decode(from: encoded)
        XCTAssertEqual(decoded, payload)
        XCTAssertNil(decoded?.knownDurationMinutes)
        XCTAssertNil(PlannerDragPayload.decode(from: "INVALID_PREFIX:abc"))
    }

    func testDropValidatorDetectsValidSlotConflictsAndQuietHours() {
        let defaults = makeDefaults("DropValidator")
        defaults.set(true, forKey: AppSettingsKeys.quietHoursEnabled)
        defaults.set(22 * 60, forKey: AppSettingsKeys.quietStartMinutes)
        defaults.set(6 * 60, forKey: AppSettingsKeys.quietEndMinutes)

        let today = DayKey.today(calendar: .gregorian())
        let existingBlock = PlannerTimeBlock(
            id: "existing",
            entityID: UUID(),
            kind: .task,
            title: "اجتماع الفريق",
            subtitle: nil,
            startMinute: 10 * 60,
            durationMinutes: 60,
            isDone: false,
            isOverdue: false,
            icon: "checklist"
        )

        let payload = PlannerDragPayload(
            entityID: UUID(),
            kind: .task,
            title: "مراجعة التقرير",
            knownDurationMinutes: 45,
            currentStartMinute: nil,
            isDone: false
        )

        // 1. Out of range
        let invalid = PlannerDropValidator.evaluateDrop(
            payload: payload,
            targetStartMinute: -30,
            forDay: today,
            existingBlocks: [existingBlock],
            defaults: defaults
        )
        XCTAssertFalse(invalid.isValid)
        XCTAssertNotNil(invalid.validationError)

        // 2. Clean slot
        let clean = PlannerDropValidator.evaluateDrop(
            payload: payload,
            targetStartMinute: 12 * 60,
            forDay: today,
            existingBlocks: [existingBlock],
            defaults: defaults
        )
        XCTAssertTrue(clean.isValid)
        XCTAssertTrue(clean.conflicts.isEmpty)
        XCTAssertFalse(clean.overlapsQuietOrSleep)
        XCTAssertFalse(clean.requiresConfirmation)

        // 3. Conflict with existing block
        let conflicted = PlannerDropValidator.evaluateDrop(
            payload: payload,
            targetStartMinute: 10 * 60 + 30,
            forDay: today,
            existingBlocks: [existingBlock],
            defaults: defaults
        )
        XCTAssertTrue(conflicted.isValid)
        XCTAssertEqual(conflicted.conflicts.count, 1)
        XCTAssertEqual(conflicted.conflicts.first?.overlapMinutes, 30)
        XCTAssertTrue(conflicted.requiresConfirmation)

        // 4. Quiet hours overlap
        let quiet = PlannerDropValidator.evaluateDrop(
            payload: payload,
            targetStartMinute: 22 * 60 + 15,
            forDay: today,
            existingBlocks: [existingBlock],
            defaults: defaults
        )
        XCTAssertTrue(quiet.isValid)
        XCTAssertTrue(quiet.overlapsQuietOrSleep)
        XCTAssertTrue(quiet.requiresConfirmation)
    }

    func testReschedulingPreservesUnknownDurationAndNeverAwardsXP() {
        let defaults = makeDefaults("RescheduleNoXP")
        let taskID = UUID()
        let habit = Habit(name: "قراءة")

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let eventsBefore = ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count

        PlannerScheduleService.rescheduleTask(taskID, toStartMinute: 14 * 60, defaults: defaults)
        let loaded = TaskPlanMetaStore.load(for: taskID, defaults: defaults)
        XCTAssertEqual(loaded.reminderMinutes, 14 * 60)
        XCTAssertNil(loaded.estimatedMinutes, "Rescheduling must not invent a duration when none existed")

        PlannerScheduleService.unscheduleTask(taskID, defaults: defaults)
        XCTAssertNil(TaskPlanMetaStore.load(for: taskID, defaults: defaults).reminderMinutes)

        PlannerScheduleService.rescheduleHabit(habit, toStartMinute: 8 * 60 + 30)
        XCTAssertEqual(habit.reminderMinutes, 510)
        PlannerScheduleService.unscheduleHabit(habit)
        XCTAssertNil(habit.reminderMinutes)

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(
            ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count,
            eventsBefore
        )
    }

    // MARK: - Track 2: Table Views

    func testTasksTableEngineFiltersAndSafeBulkActions() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        let defaults = makeDefaults("TasksTable")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10)) ?? .now
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now

        let goal = Goal(title: "إطلاق المنتج")
        let t1 = DailyTask(title: "مراجعة الواجهة", day: now)
        let t2 = DailyTask(title: "إصلاح خطأ قديم", day: yesterday)
        let t3 = DailyTask(title: "توثيق التحديث", day: now)
        t3.isDone = true

        context.insert(goal)
        context.insert(t1)
        context.insert(t2)
        context.insert(t3)

        let link = GoalTaskLink(goalID: goal.id, taskID: t1.id)
        context.insert(link)
        try context.save()

        let rows = TasksTableEngine.buildRows(
            tasks: [t1, t2, t3],
            goals: [goal],
            links: [link],
            priorities: [t1.id: .high],
            now: now,
            calendar: cal,
            defaults: defaults
        )

        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows.first { $0.id == t1.id }?.linkedGoalTitle, "إطلاق المنتج")
        XCTAssertEqual(TasksTableEngine.filter(rows, statusFilter: .overdue, now: now, calendar: cal).map(\.id), [t2.id])
        XCTAssertEqual(TasksTableEngine.filter(rows, statusFilter: .completed, now: now, calendar: cal).map(\.id), [t3.id])
        XCTAssertEqual(TasksTableEngine.filter(rows, priorityFilter: .high, now: now, calendar: cal).map(\.id), [t1.id])
        XCTAssertEqual(TasksTableEngine.filter(rows, searchQuery: "المنتج", now: now, calendar: cal).map(\.id), [t1.id])

        // Bulk reschedule & priority must not mark tasks done or award XP
        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        TasksTableEngine.applyBulkPriority(.medium, to: [t2.id], in: context)
        TasksTableEngine.applyBulkReschedule(to: tomorrow, taskIDs: [t2.id], tasks: [t1, t2, t3], in: context)

        XCTAssertFalse(t2.isDone)
        XCTAssertTrue(cal.isDate(t2.day, inSameDayAs: tomorrow))
        XCTAssertEqual(TaskPriorityService.priority(for: t2.id, in: context), .medium)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
    }

    func testGoalsTableEngineBlocksBulkCompletionAndPreservesWeightedProgress() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = ModelContext(container)
        let defaults = makeDefaults("GoalsTable")

        let g1 = Goal(title: "تطوير المهارات")
        let g2 = Goal(title: "تنظيم المكتبة")
        context.insert(g1)
        context.insert(g2)
        try context.save()

        let rows = GoalsTableEngine.buildRows(
            goals: [g1, g2],
            tasks: [],
            links: [],
            habits: [],
            defaults: defaults
        )
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(GoalsTableEngine.filter(rows, statusFilter: .active, searchQuery: "المكتبة").map(\.id), [g2.id])

        // Bulk completion must be blocked; pausing must succeed
        GoalsTableEngine.applySafeBulkStatus(.completed, to: [g1.id], goals: [g1, g2], in: context)
        XCTAssertEqual(g1.status, .active)

        GoalsTableEngine.applySafeBulkStatus(.paused, to: [g1.id], goals: [g1, g2], in: context)
        XCTAssertEqual(g1.status, .paused)
    }

    func testHabitsTableEngineShowsInsufficientDataWhenUnestablished() {
        let defaults = makeDefaults("HabitsTable")
        let today = DayKey.today(calendar: .gregorian())
        let brandNewHabit = Habit(name: "تأمل صباحي")
        brandNewHabit.createdDayKey = today.rawValue

        let rows = HabitsTableEngine.buildRows(
            habits: [brandNewHabit],
            today: today,
            calendar: .gregorian(),
            defaults: defaults
        )

        XCTAssertEqual(rows.count, 1)
        XCTAssertNil(rows.first?.consistencyPercent)
        XCTAssertEqual(rows.first?.consistencyLabel, "بيانات غير كافية")

        HabitsTableEngine.applyBulkArchive(true, habitIDs: [brandNewHabit.id], defaults: defaults)
        let afterArchive = HabitsTableEngine.buildRows(
            habits: [brandNewHabit],
            today: today,
            calendar: .gregorian(),
            defaults: defaults
        )
        XCTAssertEqual(HabitsTableEngine.filter(afterArchive, statusFilter: .all).count, 0)
        XCTAssertEqual(HabitsTableEngine.filter(afterArchive, statusFilter: .archived).map(\.id), [brandNewHabit.id])
    }

    func testTableColumnPreferencesPersistAcrossLoads() {
        let defaults = makeDefaults("TableColumns")
        let customTaskCols: Set<TasksTableColumn> = [.title, .priority, .dueDate]
        TableColumnPreferencesStore.save(customTaskCols, forKey: AppSettingsKeys.macTasksTableColumns, defaults: defaults)

        let loaded: Set<TasksTableColumn> = TableColumnPreferencesStore.load(
            forKey: AppSettingsKeys.macTasksTableColumns,
            defaultColumns: TasksTableColumn.defaultVisible,
            defaults: defaults
        )
        XCTAssertEqual(loaded, customTaskCols)
    }

    // MARK: - Track 3 & 4: Multiwindow & Command Palette Integration

    func testWorkspaceWindowIDsAreUniqueAndMappedToSupportedSections() {
        let ids = WorkspaceWindowID.allCases.map(\.rawValue)
        XCTAssertEqual(ids.count, Set(ids).count)

        XCTAssertEqual(WorkspaceWindowID.forSection(.planner), .planner)
        XCTAssertEqual(WorkspaceWindowID.forSection(.goals), .goals)
        XCTAssertEqual(WorkspaceWindowID.forSection(.library), .library)
        XCTAssertNil(WorkspaceWindowID.forSection(.dashboard))
    }

    func testSecondaryWindowRouterIsIsolatedFromMainRouter() {
        let mainRouter = AppRouter(initialSection: .dashboard)
        let secondaryRouter = AppRouter(initialSection: .planner)

        secondaryRouter.select(.tasks)
        XCTAssertEqual(mainRouter.section, .dashboard)
        XCTAssertEqual(secondaryRouter.section, .tasks)
    }

    func testCommandPaletteExecutesWindowActionWithoutMutatingMainRouter() {
        let mainRouter = AppRouter(initialSection: .dashboard)
        let shell = AppShell()
        var openedWindow: WorkspaceWindowID?

        let executor = CommandPaletteExecutor(
            router: mainRouter,
            shell: shell,
            openWindowHandler: { openedWindow = $0 }
        )

        let commands = CommandPaletteCatalog.commands(for: .dashboard, language: .arabic)
        XCTAssertTrue(commands.contains { $0.action == .openWindow(.planner) })

        executor.execute(.openWindow(.goals))
        XCTAssertEqual(openedWindow, .goals)
        XCTAssertEqual(mainRouter.section, .dashboard)
    }
}
