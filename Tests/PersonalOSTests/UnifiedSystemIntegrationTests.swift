import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class UnifiedSystemIntegrationTests: XCTestCase {

    private var containers: [ModelContainer] = []

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeContext() -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return container.mainContext
    }

    private func cleanDefaults(_ suite: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    // MARK: - Scenario A: Habit Execution & Idempotent XP

    func testScenarioA_HabitExecutionAcrossSourcesIsIdempotent() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.ScenarioA")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "الرياضة الصباحية")
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)

        let goal = Goal(title: "تحسين اللياقة")
        context.insert(goal)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.linkedHabitIDs = [habit.id]
        }
        try context.save()

        // تنفيذ الإكمال لأول مرة (مثلاً من لوحة التحكم)
        let first = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "dashboard", in: context, defaults: defaults)
        XCTAssertTrue(first.isCompleted)
        XCTAssertEqual(first.xpAwarded, RewardEngine.xpPerHabitLog)
        XCTAssertEqual(first.affectedGoalIDs, [goal.id])

        // تكرار الإكمال من الإضافة السريعة أو شاشة العادات
        let second = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "quick_capture", in: context, defaults: defaults)
        XCTAssertTrue(second.isCompleted)
        XCTAssertEqual(second.xpAwarded, 0)

        let events = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        let habitEvents = events.filter { $0.eventKey == "habit:\(habit.id.uuidString):\(today.rawValue)" }
        XCTAssertEqual(habitEvents.count, 1)

        let txs = ActivityLedgerPersistence.loadTransactions(defaults: defaults)
        XCTAssertEqual(txs.count, 1)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerHabitLog)

        let progress = [habit].dailyProgress(on: today, defaults: defaults)
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(progress.total, 1)

        let rewards = RewardEngine.evaluate(habits: [habit], tasks: [], goals: [goal], today: today, defaults: defaults)
        XCTAssertGreaterThanOrEqual(rewards.totalXP, RewardEngine.xpPerHabitLog)
    }

    // MARK: - Scenario B: Reading Sessions, Book, Habit, Goal & No Duplicates

    func testScenarioB_ReadingTwoSessionsUpdatesBookHabitGoalWithoutDuplicates() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.ScenarioB")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "قراءة يومية")
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        HabitProgressService.setConfig(counted: true, target: 30, unit: "صفحة", for: habit, in: context)

        let goal = Goal(title: "قراءة كتاب كامل")
        context.insert(goal)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 200, currentValue: 0, unit: "صفحة")
            ext.linkedHabitIDs = [habit.id]
        }

        let book = LibraryBook(
            title: "العادات الذرية",
            totalPages: 200,
            currentPage: 0,
            linkedHabitID: habit.id,
            linkedGoalID: goal.id
        )
        LibraryPersistence.upsertBook(book, defaults: defaults)
        try context.save()

        let session1ID = UUID()
        let out1 = ActivityProgressEngine.recordReadingSession(
            sessionID: session1ID,
            bookID: nil, // يتحقق من الربط التلقائي عبر linkedHabitID
            habit: habit,
            pagesRead: 15,
            fromPage: 1,
            toPage: 15,
            durationSeconds: 900,
            isDigital: true,
            on: today,
            in: context,
            defaults: defaults
        )

        let session2ID = UUID()
        let out2 = ActivityProgressEngine.recordReadingSession(
            sessionID: session2ID,
            bookID: book.id,
            habit: habit,
            pagesRead: 10,
            fromPage: 16,
            toPage: 25,
            durationSeconds: 600,
            isDigital: false,
            on: today,
            in: context,
            defaults: defaults
        )

        // إعادة استدعاء بنفس sessionID لا يكرر المكافأة أو السجل
        let duplicateOut = ActivityProgressEngine.recordReadingSession(
            sessionID: session2ID,
            bookID: book.id,
            habit: habit,
            pagesRead: 0,
            fromPage: 16,
            toPage: 25,
            durationSeconds: 600,
            isDigital: false,
            on: today,
            in: context,
            defaults: defaults
        )
        XCTAssertEqual(duplicateOut.xpAwarded, 0)
        XCTAssertEqual(out1.xpAwarded, 15)
        XCTAssertEqual(out2.xpAwarded, 15)

        let bookSessions = LibraryPersistence.sessions(for: book.id, defaults: defaults)
        XCTAssertEqual(bookSessions.count, 2)
        XCTAssertEqual(bookSessions.reduce(0) { $0 + $1.durationSeconds }, 1500)
        XCTAssertEqual(bookSessions.reduce(0) { $0 + $1.pagesRead }, 25)

        let updatedBook = LibraryPersistence.book(for: book.id, defaults: defaults)
        XCTAssertEqual(updatedBook?.currentPage, 25)

        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: today, in: context), 25)

        let extGoal = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
        XCTAssertEqual(extGoal.target?.currentValue, 25)

        let ledgerEvents = ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.domain == .reading }
        XCTAssertEqual(ledgerEvents.count, 2)
    }

    // MARK: - Scenario C: Tasks, Goals, Undo & Deleted Task Restoration

    func testScenarioC_TaskGoalCompletionUndoAndDeleteRestore() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.ScenarioC")

        let goal = Goal(title: "إطلاق الإصدار الأول")
        let task1 = DailyTask(title: "اختبار البناء")
        let task2 = DailyTask(title: "مراجعة الواجهة")
        context.insert(goal)
        context.insert(task1)
        context.insert(task2)
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task1.id))
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task2.id))
        try context.save()

        // 1. إكمال المهمة الأولى
        let completeOutcome = ActivityProgressEngine.toggleTask(task1, in: context, defaults: defaults)
        XCTAssertTrue(completeOutcome.isCompleted)
        XCTAssertEqual(completeOutcome.xpAwarded, RewardEngine.xpPerTask)

        var links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        var prog = goal.progress(tasks: [task1, task2], links: links)
        XCTAssertEqual(prog.done, 1)
        XCTAssertEqual(prog.total, 2)

        // 2. التراجع عن الإكمال
        let undoOutcome = ActivityProgressEngine.toggleTask(task1, in: context, defaults: defaults)
        XCTAssertFalse(undoOutcome.isCompleted)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)

        prog = goal.progress(tasks: [task1, task2], links: links)
        XCTAssertEqual(prog.done, 0)

        // 3. إعادة الإكمال لا ينشئ معاملة مكافأة مكررة
        let reComplete = ActivityProgressEngine.toggleTask(task1, in: context, defaults: defaults)
        XCTAssertEqual(reComplete.xpAwarded, RewardEngine.xpPerTask)
        XCTAssertEqual(ActivityLedgerPersistence.loadTransactions(defaults: defaults).count, 1)

        // 4. حذف مهمة مرتبطة بهدف ثم استعادتها مع الحفاظ على ربط الهدف
        let snapshot = DeletedTaskSnapshot(task2, goalID: goal.id, priority: .high)
        GoalLinkService.removeLinks(forTaskID: task2.id, from: links, in: context)
        context.delete(task2)
        try context.save()

        let restoredTask = snapshot.restore(in: context)
        try context.save()

        links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        let restoredGoalID = GoalLinkService.goalID(for: restoredTask, in: links)
        XCTAssertEqual(restoredGoalID, goal.id)
    }

    // MARK: - Scenario D: Adhkar Session Persistence, Idempotency & Linked Habit

    func testScenarioD_AdhkarSessionResumeIdempotencyAndLinkedHabit() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.ScenarioD")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "أذكار الصباح")
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        // جلسة جزئية
        let partial = ActivityProgressEngine.completeAdhkarSession(
            period: .morning,
            completedItems: 3,
            totalItems: 10,
            linkedHabits: [habit],
            on: today,
            in: context,
            defaults: defaults
        )
        XCTAssertFalse(partial.isCompleted)
        XCTAssertEqual(partial.xpAwarded, 0)
        XCTAssertFalse(habit.isCompleted(on: today))

        // إكمال الجلسة + محاكاة تكرار الإشعار
        let done1 = ActivityProgressEngine.completeAdhkarSession(
            period: .morning,
            completedItems: 10,
            totalItems: 10,
            linkedHabits: [habit],
            on: today,
            in: context,
            defaults: defaults
        )
        let done2 = ActivityProgressEngine.completeAdhkarSession(
            period: .morning,
            completedItems: 10,
            totalItems: 10,
            linkedHabits: [habit],
            on: today,
            in: context,
            defaults: defaults
        )

        XCTAssertTrue(done1.isCompleted)
        XCTAssertEqual(done1.xpAwarded, RewardEngine.xpPerHabitLog)
        XCTAssertEqual(done2.xpAwarded, 0)
        XCTAssertTrue(habit.isCompleted(on: today))

        let events = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        XCTAssertTrue(events.allSatisfy { !$0.eventKey.hasPrefix("adhkar:") })
        XCTAssertEqual(events.filter { $0.eventKey == "habit:\(habit.id.uuidString):\(today.rawValue)" }.count, 1)

        let history = AdhkarHistoryStore.loadAll(defaults: defaults)
        XCTAssertEqual(history.filter { $0.period == .morning && $0.dayKey == today.rawValue }.count, 1)
    }

    // MARK: - Scenario E: Routine Step Linked to Habit & Undo Synchronization

    func testScenarioE_RoutineStepAndLinkedHabitSyncAndUndo() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.ScenarioE")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "شرب الماء")
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let step = RoutineStep(title: "كوب ماء", durationMinutes: 2, linkedHabitID: habit.id)
        let routine = Routine(title: "روتين الصباح", kind: .morning, steps: [step])
        var routineState = GoalRoutinePersistence.load(defaults: defaults)
        routineState.routines.append(routine)
        GoalRoutinePersistence.save(routineState, defaults: defaults)

        let log1 = RoutineEngine.toggleStep(step.id, in: routine, on: today, defaults: defaults)
        XCTAssertTrue(log1.completedStepIDs.contains(step.id))
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "routine", in: context, defaults: defaults)
        XCTAssertTrue(habit.isCompleted(on: today))

        // التراجع عن خطوة الروتين يعكس العادة وسجلها
        let log2 = RoutineEngine.toggleStep(step.id, in: routine, on: today, defaults: defaults)
        XCTAssertFalse(log2.completedStepIDs.contains(step.id))
        _ = ActivityProgressEngine.toggleHabit(habit, on: today, source: "routine", in: context, defaults: defaults)
        XCTAssertFalse(habit.isCompleted(on: today))
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)
    }

    // MARK: - Scenario F: Recovery Privacy, History Preservation & Zero Inappropriate XP

    func testScenarioF_RecoveryCravingResistanceSetbackPrivacyAndHistory() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.ScenarioF")
        let yesterday = DayKey.today(calendar: .gregorian()).adding(days: -1)
        let today = DayKey.today(calendar: .gregorian())

        let recoveryHabit = Habit(name: "تقليل السكر")
        recoveryHabit.createdDayKey = yesterday.rawValue
        context.insert(recoveryHabit)
        recoveryHabit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: recoveryHabit, on: yesterday, in: context)
        try context.save()

        let craving = ActivityProgressEngine.recordRecoveryEvent(
            habit: recoveryHabit, kind: .cravingLogged, trigger: .boredom, on: today, in: context, defaults: defaults
        )
        let resisted = ActivityProgressEngine.recordRecoveryEvent(
            habit: recoveryHabit, kind: .urgeResisted, trigger: .anxiety, on: today, in: context, defaults: defaults
        )
        XCTAssertEqual(craving.xpAwarded, 0)
        XCTAssertEqual(resisted.xpAwarded, 0)
        XCTAssertTrue(recoveryHabit.isCompleted(on: today))

        let setback = ActivityProgressEngine.recordRecoveryEvent(
            habit: recoveryHabit, kind: .slipLogged, trigger: .exhaustion, on: today, in: context, defaults: defaults
        )
        XCTAssertEqual(setback.xpAwarded, 0)
        XCTAssertFalse(recoveryHabit.isCompleted(on: today))
        // السجل التاريخي السابق يظل سليماً
        XCTAssertTrue(recoveryHabit.isCompleted(on: yesterday))

        let publicFeed = ActivityLedgerPersistence.publicTimeline(includePrivate: false, defaults: defaults)
        XCTAssertTrue(publicFeed.allSatisfy { $0.domain != .recovery })

        let privateFeed = ActivityLedgerPersistence.publicTimeline(includePrivate: true, defaults: defaults)
        XCTAssertEqual(privateFeed.filter { $0.domain == .recovery }.count, 3)

        let stats = BadHabitRecoveryPersistence.recoveryStats(for: recoveryHabit, defaults: defaults)
        XCTAssertEqual(stats.urgesResisted, 1)
    }

    // MARK: - Backup & Restore (Clean, Twice, Missing PDF) + DayKey Timezone Boundaries

    func testBackupDoubleRestoreIdempotencyAndMissingPDFGraceful() throws {
        let source = makeContext()
        let srcDefaults = cleanDefaults("Unified.BackupSrc")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "مذاكرة")
        habit.createdDayKey = today.rawValue
        let goal = Goal(title: "إتقان Swift")
        let task = DailyTask(title: "بناء الاختبارات")
        source.insert(habit)
        source.insert(goal)
        source.insert(task)
        contextSave(source)

        contextLink(goal: goal, task: task, in: source)
        _ = ActivityProgressEngine.toggleHabit(habit, on: today, source: "test", in: source, defaults: srcDefaults)
        _ = ActivityProgressEngine.toggleTask(task, in: source, defaults: srcDefaults)

        let missingPDFName = "nonexistent-\(UUID().uuidString).pdf"
        HabitSmartPersistence.updateProfile(for: habit.id, defaults: srcDefaults) { p in
            p.bookConfig.pdfFileName = missingPDFName
        }

        let exported = try BackupService.export(from: source, defaults: srcDefaults)

        let target = makeContext()
        let dstDefaults = cleanDefaults("Unified.BackupDst")

        let firstRestore = try BackupService.restore(exported, into: target, defaults: dstDefaults)
        let secondRestore = try BackupService.restore(exported, into: target, defaults: dstDefaults)

        XCTAssertEqual(firstRestore.habitsAdded, 1)
        XCTAssertEqual(firstRestore.tasksAdded, 1)
        XCTAssertEqual(firstRestore.goalsAdded, 1)
        XCTAssertEqual(firstRestore.activityEventsAdded, 2)
        XCTAssertEqual(firstRestore.rewardTransactionsAdded, 2)

        // الاستعادة الثانية للنسخة نفسها لا تضاعف أي سجل
        XCTAssertEqual(secondRestore.habitsAdded, 0)
        XCTAssertEqual(secondRestore.tasksAdded, 0)
        XCTAssertEqual(secondRestore.goalsAdded, 0)
        XCTAssertEqual(secondRestore.activityEventsAdded, 0)
        XCTAssertEqual(secondRestore.rewardTransactionsAdded, 0)

        // ملف PDF المفقود لا يسبب أي انهيار ويُكتشف بأمان
        XCTAssertFalse(PDFBookStorage.exists(fileName: missingPDFName))
    }

    func testDayKeyTimezoneBoundaries() throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!

        var riyadhCal = Calendar(identifier: .gregorian)
        riyadhCal.timeZone = TimeZone(secondsFromGMT: 3 * 3600)!

        // 2026-12-09 22:30 UTC == 2026-12-10 01:30 (+03:00)
        let comps = DateComponents(year: 2026, month: 12, day: 9, hour: 22, minute: 30)
        let instant = utcCal.date(from: comps)!

        let utcKey = DayKey(date: instant, calendar: utcCal)
        let riyadhKey = DayKey(date: instant, calendar: riyadhCal)

        XCTAssertEqual(utcKey.rawValue, "2026-12-09")
        XCTAssertEqual(riyadhKey.rawValue, "2026-12-10")
        XCTAssertEqual(utcKey.adding(days: 1), riyadhKey)
    }

    // MARK: - Phase 1: Counted Habit Engine Sync, Orphan Cleanup & Backup Privacy/Settings

    func testPhase1_CountedHabitProgressAndUndoSyncsLedgerAndRewards() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1.Counted")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "شرب الماء")
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        HabitProgressService.setConfig(counted: true, target: 4, unit: "أكواب", for: habit, in: context)
        try context.save()

        let step1 = ActivityProgressEngine.incrementCountedHabit(by: 2, for: habit, on: today, source: "test", in: context, defaults: defaults)
        XCTAssertFalse(step1.isCompleted)
        XCTAssertEqual(step1.xpAwarded, 0)

        let step2 = ActivityProgressEngine.incrementCountedHabit(by: 2, for: habit, on: today, source: "test", in: context, defaults: defaults)
        XCTAssertTrue(step2.isCompleted)
        XCTAssertEqual(step2.xpAwarded, RewardEngine.xpPerHabitLog)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerHabitLog)

        let resetOut = ActivityProgressEngine.setCountedHabitProgress(0, for: habit, on: today, source: "test", in: context, defaults: defaults)
        XCTAssertFalse(resetOut.isCompleted)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)
    }

    func testPhase1_OrphanCleanupOnHabitGoalTaskDeletion() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1.Orphans")

        let habit = Habit(name: "تمرين")
        let goal = Goal(title: "لياقة")
        let task = DailyTask(title: "جري")
        context.insert(habit)
        context.insert(goal)
        context.insert(task)
        context.insert(SleepHabitLink(habitID: habit.id, role: .windDown))
        context.insert(HabitConfig(habitID: habit.id, kindRaw: HabitConfig.kindCounted, targetCount: 3, unit: "دقائق"))
        try context.save()

        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.linkedHabitIDs = [habit.id]
        }
        TaskPlanMetaStore.save(
            TaskPlanMetaStore.Meta(reminderMinutes: 60, estimatedMinutes: 30),
            for: task.id,
            defaults: defaults
        )
        let book = LibraryBook(title: "كتاب مرتبط", totalPages: 120, linkedHabitID: habit.id, linkedGoalID: goal.id)
        LibraryPersistence.upsertBook(book, defaults: defaults)

        ActivityProgressEngine.cleanupOrphansForDeletedHabit(id: habit.id, in: context, defaults: defaults)
        let sleepLinksAfterHabit = try context.fetch(FetchDescriptor<SleepHabitLink>())
        XCTAssertTrue(sleepLinksAfterHabit.isEmpty)
        XCTAssertFalse(GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults).linkedHabitIDs.contains(habit.id))
        XCTAssertNil(LibraryPersistence.book(for: book.id, defaults: defaults)?.linkedHabitID)

        ActivityProgressEngine.cleanupOrphansForDeletedTask(id: task.id, defaults: defaults)
        XCTAssertEqual(TaskPlanMetaStore.load(for: task.id, defaults: defaults), TaskPlanMetaStore.Meta())

        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.linkedHabitIDs = [habit.id]
        }
        ActivityProgressEngine.cleanupOrphansForDeletedGoal(id: goal.id, defaults: defaults)
        XCTAssertTrue(GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults).linkedHabitIDs.isEmpty)
        XCTAssertNil(LibraryPersistence.book(for: book.id, defaults: defaults)?.linkedGoalID)
    }

    func testPhase1_BackupAppSettingsAndRecoveryPrivacyGating() throws {
        let source = makeContext()
        let srcDefaults = cleanDefaults("Unified.Phase1.BackupSrc")

        srcDefaults.set(AppVisualTheme.aurora.rawValue, forKey: AppSettingsKeys.visualTheme)
        srcDefaults.set(true, forKey: AppSettingsKeys.quietHoursEnabled)
        srcDefaults.set(23 * 60, forKey: AppSettingsKeys.quietStartMinutes)

        let habit = Habit(name: "تعافي")
        source.insert(habit)
        try source.save()

        var privacy = RecoveryPrivacySettings()
        privacy.includeInBackup = false
        BadHabitRecoveryPersistence.savePrivacySettings(privacy, defaults: srcDefaults)
        BadHabitRecoveryPersistence.logEvent(
            BadHabitRecoveryEvent(dayKey: "2026-12-10", kind: .urgeResisted),
            for: habit.id,
            defaults: srcDefaults
        )

        let exportedPrivate = try BackupService.export(from: source, defaults: srcDefaults)
        let target = makeContext()
        let dstDefaults = cleanDefaults("Unified.Phase1.BackupDst")
        _ = try BackupService.restore(exportedPrivate, into: target, defaults: dstDefaults)

        XCTAssertEqual(dstDefaults.string(forKey: AppSettingsKeys.visualTheme), AppVisualTheme.aurora.rawValue)
        XCTAssertEqual(dstDefaults.bool(forKey: AppSettingsKeys.quietHoursEnabled), true)
        XCTAssertEqual(dstDefaults.integer(forKey: AppSettingsKeys.quietStartMinutes), 23 * 60)
        XCTAssertTrue(BadHabitRecoveryPersistence.events(for: habit.id, defaults: dstDefaults).isEmpty)
    }

    // MARK: - Phase 1A: Unified Activity Contracts, RewardEngine Invariants & 1500-Event Layering

    func testPhase1A_FocusLearningRoutineGoalStatusAndMilestoneThroughEngine() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1A.Paths")
        let today = DayKey.today(calendar: .gregorian())

        let goal = Goal(title: "إتقان معمارية Swift")
        let habit = Habit(name: "تطبيق يومي")
        habit.createdDayKey = today.rawValue
        context.insert(goal)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.linkedHabitIDs = [habit.id]
            ext.milestones = [GoalMilestone(title: "إنهاء الوحدة الأولى")]
        }
        try context.save()

        // 1. Focus Session -> WellbeingIntelligenceEngine (SSOT) + ActivityLedger
        let (focusRecord, focusOutcome) = ActivityProgressEngine.recordFocusSession(
            title: "جلسة تصميم",
            durationMinutes: 25,
            linkedHabitID: habit.id,
            defaults: defaults
        )
        XCTAssertTrue(focusOutcome.isCompleted)
        XCTAssertEqual(focusOutcome.xpAwarded, 10)
        XCTAssertEqual(focusOutcome.affectedGoalIDs, [goal.id])
        XCTAssertEqual(WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults).first?.id, focusRecord.id)

        // 2. Learning Lesson -> LearningKnowledgeStore (SSOT) + ActivityLedger + Undo
        let lesson = LearningLesson(title: "الدرس الأول", durationMinutes: 30)
        let course = LearningCourse(title: "دورة SwiftUI", lessons: [lesson], linkedGoalID: goal.id)
        LearningKnowledgeStore.upsertCourse(course, defaults: defaults)

        let lessonDone = ActivityProgressEngine.toggleLearningLesson(lesson.id, in: course.id, defaults: defaults)
        XCTAssertTrue(lessonDone.outcome.isCompleted)
        XCTAssertEqual(lessonDone.outcome.xpAwarded, 10)
        XCTAssertEqual(lessonDone.outcome.affectedGoalIDs, [goal.id])
        XCTAssertEqual(lessonDone.course?.completedLessonsCount, 1)

        let lessonUndo = ActivityProgressEngine.toggleLearningLesson(lesson.id, in: course.id, defaults: defaults)
        XCTAssertFalse(lessonUndo.outcome.isCompleted)
        XCTAssertEqual(lessonUndo.course?.completedLessonsCount, 0)

        // 3. Routine Step -> RoutineEngine + Habit Sync + Full Routine XP + Undo
        let step = RoutineStep(title: "مراجعة الكود", durationMinutes: 10, linkedHabitID: habit.id)
        let routine = Routine(title: "روتين الصباح", kind: .morning, steps: [step])
        var rState = GoalRoutinePersistence.load(defaults: defaults)
        rState.routines.append(routine)
        GoalRoutinePersistence.save(rState, defaults: defaults)

        let routineDone = ActivityProgressEngine.toggleRoutineStep(step.id, in: routine, habits: [habit], on: today, in: context, defaults: defaults)
        XCTAssertTrue(routineDone.outcome.isCompleted)
        XCTAssertTrue(habit.isCompleted(on: today))
        XCTAssertEqual(routineDone.outcome.xpAwarded, RewardEngine.xpPerHabitLog + 20)

        let routineUndo = ActivityProgressEngine.toggleRoutineStep(step.id, in: routine, habits: [habit], on: today, in: context, defaults: defaults)
        XCTAssertFalse(routineUndo.outcome.isCompleted)
        XCTAssertFalse(habit.isCompleted(on: today))

        // 4. Goal Milestone & Goal Status -> SSOT + ActivityLedger
        let milestoneID = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults).milestones[0].id
        let msOut = ActivityProgressEngine.toggleGoalMilestone(milestoneID, for: goal.id, defaults: defaults)
        XCTAssertTrue(msOut.isCompleted)
        XCTAssertEqual(msOut.xpAwarded, 0)

        let goalDone = ActivityProgressEngine.setGoalStatus(goal, to: .completed, in: context, defaults: defaults)
        XCTAssertTrue(goalDone.isCompleted)
        XCTAssertEqual(goalDone.xpAwarded, RewardEngine.xpPerGoal)

        let goalReopen = ActivityProgressEngine.setGoalStatus(goal, to: .active, in: context, defaults: defaults)
        XCTAssertFalse(goalReopen.isCompleted)
    }

    func testPhase1A_RewardEngineBaselineXPRulesAndNoDuplication() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1A.Rewards")
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "قراءة")
        habit.createdDayKey = today.rawValue
        let task = DailyTask(title: "مهمة يومية")
        let goal = Goal(title: "هدف شخصي")
        context.insert(habit)
        context.insert(task)
        context.insert(goal)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        // تنفيذ الإنجازات عبر المحرك الموحد
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults)
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        _ = ActivityProgressEngine.setGoalStatus(goal, to: .completed, in: context, defaults: defaults)
        _ = ActivityProgressEngine.recordFocusSession(title: "تركيز", durationMinutes: 25, defaults: defaults)

        // التحقق من عدم تضاعف الـ XP للعادة/المهمة/الهدف عند التقييم
        // 15 (habit) + 10 (task) + 50 (goal) + 20 (half day) + 15 (full day) + 25 (first_step) + 100 (goal_getter) + 10 (focus extra) = 245
        let summary1 = RewardEngine.evaluate(habits: [habit], tasks: [task], goals: [goal], today: today, defaults: defaults)
        XCTAssertEqual(summary1.totalXP, 245)

        // إعادة استدعاء التقييم لا تغير الرصيد ولا تكرر الشارات
        let summary2 = RewardEngine.evaluate(habits: [habit], tasks: [task], goals: [goal], today: today, defaults: defaults)
        XCTAssertEqual(summary2.totalXP, 245)
        XCTAssertTrue(summary2.newlyUnlockedBadges.isEmpty)

        // إعادة استدعاء markHabitCompleted لا تضاعف XP
        let dupHabit = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "widget", in: context, defaults: defaults)
        XCTAssertEqual(dupHabit.xpAwarded, 0)
        let summary3 = RewardEngine.evaluate(habits: [habit], tasks: [task], goals: [goal], today: today, defaults: defaults)
        XCTAssertEqual(summary3.totalXP, 245)
    }

    func testPhase1A_ActivityLedger1500CapDoesNotAffectHistoricalAggregator() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1A.Ledger1500")
        let today = DayKey.today(calendar: .gregorian())
        let oldDay = today.adding(days: -100)

        let habit = Habit(name: "عادة تاريخية")
        habit.createdDayKey = oldDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: habit, on: oldDay, in: context)
        try context.save()

        // تعبئة السجل بأكثر من 1500 حدث حديث بحيث يُحذف الحدث القديم من نافذة ActivityLedgerPersistence
        let oldEvent = ActivityEvent(
            eventKey: "habit:\(habit.id.uuidString):\(oldDay.rawValue)",
            domain: .habit,
            title: habit.name,
            dayKey: oldDay.rawValue,
            timestamp: oldDay.date()
        )
        var events: [ActivityEvent] = [oldEvent]
        for idx in 0..<(ActivityLedgerPersistence.maxStoredEvents + 50) {
            events.append(ActivityEvent(
                eventKey: "synthetic:\(idx)",
                domain: .focus,
                title: "حدث \(idx)",
                dayKey: today.rawValue,
                timestamp: Date.now.addingTimeInterval(TimeInterval(idx))
            ))
        }
        ActivityLedgerPersistence.saveEvents(events, defaults: defaults)

        let storedEvents = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        XCTAssertEqual(storedEvents.count, ActivityLedgerPersistence.maxStoredEvents)
        XCTAssertFalse(storedEvents.contains(where: { $0.eventKey == oldEvent.eventKey }))

        // التحليلات التاريخية عبر ActivityHistoryAggregator تقرأ من SSOT مباشرة وتظل دقيقة
        let history = ActivityHistoryAggregator.summarize(
            from: oldDay,
            to: today,
            habits: [habit],
            tasks: [],
            goals: [],
            sleepLogs: [],
            defaults: defaults
        )
        XCTAssertEqual(history.habitCompletions, 1)
        XCTAssertEqual(history.recentLedgerEventCount, ActivityLedgerPersistence.maxStoredEvents)
    }

    func testPhase1A_SleepCreateUpdateDeleteThroughEngineWithoutDuplicateEventsOrXP() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1A.Sleep")

        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let yesterday = today.adding(days: -1)
        let bed = SleepCalculationService.wallClockDate(on: yesterday, minutes: 23 * 60, calendar: cal)
        let wake = SleepCalculationService.wallClockDate(on: today, minutes: 6 * 60, calendar: cal)

        let (log, createOut) = try ActivityProgressEngine.recordSleepLog(
            bedtime: bed,
            wakeTime: wake,
            qualityRating: 4,
            in: context,
            defaults: defaults
        )
        XCTAssertTrue(createOut.isCompleted)
        XCTAssertEqual(createOut.xpAwarded, 0)
        XCTAssertEqual(ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.domain == .sleep }.count, 1)

        // تعديل سجل النوم القائم لا يكرر الحدث ولا يصرف XP
        let laterWake = SleepCalculationService.wallClockDate(on: today, minutes: 7 * 60, calendar: cal)
        let updateOut = try ActivityProgressEngine.updateSleepLog(
            log,
            bedtime: bed,
            wakeTime: laterWake,
            qualityRating: 5,
            notes: "تحديث",
            interruptions: [],
            in: context,
            defaults: defaults
        )
        XCTAssertEqual(updateOut.xpAwarded, 0)
        let sleepEvents = ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.domain == .sleep }
        XCTAssertEqual(sleepEvents.count, 1)
        XCTAssertEqual(sleepEvents.first?.quantity, 480)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)

        // حذف سجل النوم يزيله من SwiftData ومن السجل الزمني
        try ActivityProgressEngine.deleteSleepLog(log, in: context, defaults: defaults)
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.domain == .sleep }.isEmpty)
        XCTAssertEqual((try? context.fetch(FetchDescriptor<SleepLog>()))?.count, 0)
    }

    func testPhase1A_DeleteBookRemovesItsSessionsFromHistoryWithoutAffectingOtherBooks() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1A.DeleteBook")
        let today = DayKey.today(calendar: .gregorian())

        let bookA = LibraryBook(title: "كتاب أ", totalPages: 200)
        let bookB = LibraryBook(title: "كتاب ب", totalPages: 150)
        LibraryPersistence.upsertBook(bookA, defaults: defaults)
        LibraryPersistence.upsertBook(bookB, defaults: defaults)

        _ = ActivityProgressEngine.recordReadingSession(
            bookID: bookA.id,
            habit: nil,
            pagesRead: 25,
            fromPage: 1,
            toPage: 25,
            durationSeconds: 1200,
            isDigital: false,
            on: today,
            in: context,
            defaults: defaults
        )
        _ = ActivityProgressEngine.recordReadingSession(
            bookID: bookB.id,
            habit: nil,
            pagesRead: 15,
            fromPage: 1,
            toPage: 15,
            durationSeconds: 900,
            isDigital: true,
            on: today,
            in: context,
            defaults: defaults
        )

        LibraryPersistence.deleteBookRecord(id: bookA.id, defaults: defaults)

        XCTAssertTrue(LibraryPersistence.sessions(for: bookA.id, defaults: defaults).isEmpty)
        XCTAssertEqual(LibraryPersistence.sessions(for: bookB.id, defaults: defaults).count, 1)

        let history = ActivityHistoryAggregator.summarize(
            from: today,
            to: today,
            habits: [],
            tasks: [],
            goals: [],
            sleepLogs: [],
            defaults: defaults
        )
        XCTAssertEqual(history.readingPages, 15)
        XCTAssertEqual(history.readingMinutes, 15)
    }

    func testPhase1A_AddTaskIntentCreatesTaskWithoutCompletionEventOrXP() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1A.AddTaskIntent")
        let today = DayKey.today(calendar: .gregorian())

        let created = try AddTaskIntent.createTask(title: "مراجعة الميزانية", in: context)
        XCTAssertFalse(created.isDone)
        XCTAssertNil(created.completedAt)

        let fetched = try context.fetch(FetchDescriptor<DailyTask>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.title, "مراجعة الميزانية")

        // إنشاء المهمة لا يسجل ActivityEvent ولا يمنح XP
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).isEmpty)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)

        let rewards = RewardEngine.evaluate(habits: [], tasks: fetched, goals: [], today: today, defaults: defaults)
        XCTAssertEqual(rewards.totalXP, 0)
    }

    // MARK: - Phase 1B: Unified Domain Relationships & Impact Separation

    func testPhase1B_ActivityWithoutGoalWorksIndependently() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.NoGoal")
        let today = DayKey.today(calendar: .gregorian())

        let task = DailyTask(title: "مهمة مستقلة")
        let habit = Habit(name: "عادة مستقلة")
        habit.createdDayKey = today.rawValue
        context.insert(task)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let taskOutcome = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        XCTAssertTrue(taskOutcome.isCompleted)
        XCTAssertTrue(taskOutcome.affectedGoalIDs.isEmpty)
        XCTAssertEqual(taskOutcome.xpAwarded, RewardEngine.xpPerTask)

        let habitOutcome = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults)
        XCTAssertTrue(habitOutcome.isCompleted)
        XCTAssertTrue(habitOutcome.affectedGoalIDs.isEmpty)
        XCTAssertEqual(habitOutcome.xpAwarded, RewardEngine.xpPerHabitLog)

        let (_, focusOutcome) = ActivityProgressEngine.recordFocusSession(
            title: "تركيز مستقل",
            durationMinutes: 25,
            linkedTaskID: task.id,
            in: context,
            defaults: defaults
        )
        XCTAssertTrue(focusOutcome.isCompleted)
        XCTAssertTrue(focusOutcome.affectedGoalIDs.isEmpty)
    }

    func testPhase1B_ActivityLinkedToSingleGoalComputesAffectedGoalIDs() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.SingleGoal")
        let today = DayKey.today(calendar: .gregorian())

        let goal = Goal(title: "هدف واحد")
        let task = DailyTask(title: "مهمة مرتبطة")
        let habit = Habit(name: "عادة مرتبطة")
        habit.createdDayKey = today.rawValue
        context.insert(goal)
        context.insert(task)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertTrue(DomainRelationshipService.linkTask(task.id, toGoalID: goal.id, in: context, links: links))
        XCTAssertTrue(DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults))
        try context.save()

        let taskOut = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        XCTAssertEqual(taskOut.affectedGoalIDs, [goal.id])

        let habitOut = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults)
        XCTAssertEqual(habitOut.affectedGoalIDs, [goal.id])
    }

    func testPhase1B_ActivityLinkedToMultipleGoalsManyToMany() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.ManyToMany")
        let today = DayKey.today(calendar: .gregorian())

        let goalA = Goal(title: "هدف أ")
        let goalB = Goal(title: "هدف ب")
        let task = DailyTask(title: "مهمة مشتركة")
        let habit = Habit(name: "عادة مشتركة")
        habit.createdDayKey = today.rawValue
        context.insert(goalA)
        context.insert(goalB)
        context.insert(task)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        var links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertTrue(DomainRelationshipService.linkTask(task.id, toGoalID: goalA.id, in: context, links: links))
        links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertTrue(DomainRelationshipService.linkTask(task.id, toGoalID: goalB.id, in: context, links: links))

        XCTAssertTrue(DomainRelationshipService.linkHabit(habit.id, toGoalID: goalA.id, defaults: defaults))
        XCTAssertTrue(DomainRelationshipService.linkHabit(habit.id, toGoalID: goalB.id, defaults: defaults))
        try context.save()

        let taskOut = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        XCTAssertEqual(Set(taskOut.affectedGoalIDs), Set([goalA.id, goalB.id]))

        let habitOut = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults)
        XCTAssertEqual(Set(habitOut.affectedGoalIDs), Set([goalA.id, goalB.id]))
    }

    func testPhase1B_UnlinkRelationshipPreservesActivityAndGoal() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.Unlink")

        let goalA = Goal(title: "هدف أ")
        let goalB = Goal(title: "هدف ب")
        let task = DailyTask(title: "مهمة")
        let habit = Habit(name: "عادة")
        context.insert(goalA)
        context.insert(goalB)
        context.insert(task)
        context.insert(habit)
        try context.save()

        var links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.linkTask(task.id, toGoalID: goalA.id, in: context, links: links)
        links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.linkTask(task.id, toGoalID: goalB.id, in: context, links: links)
        _ = DomainRelationshipService.linkHabit(habit.id, toGoalID: goalA.id, defaults: defaults)
        _ = DomainRelationshipService.linkHabit(habit.id, toGoalID: goalB.id, defaults: defaults)
        try context.save()

        // فك الارتباط من goalA فقط
        links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        let removedTaskLinks = DomainRelationshipService.unlinkTask(task.id, fromGoalID: goalA.id, in: context, links: links)
        XCTAssertEqual(removedTaskLinks, 1)
        XCTAssertTrue(DomainRelationshipService.unlinkHabit(habit.id, fromGoalID: goalA.id, defaults: defaults))
        try context.save()

        // الكيانات تبقى موجودة، والارتباط مع goalB يظل سليماً
        XCTAssertEqual((try context.fetch(FetchDescriptor<DailyTask>())).count, 1)
        XCTAssertEqual((try context.fetch(FetchDescriptor<Habit>())).count, 1)
        XCTAssertEqual((try context.fetch(FetchDescriptor<Goal>())).count, 2)
        XCTAssertEqual(DomainRelationshipService.affectedGoalIDs(forTaskID: task.id, in: context), [goalB.id])
        XCTAssertEqual(DomainRelationshipService.affectedGoalIDs(forHabitID: habit.id, defaults: defaults), [goalB.id])
    }

    func testPhase1B_DeleteGoalCleansUpRelationshipsWithoutDeletingActivities() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.DeleteGoal")

        let goal = Goal(title: "هدف محذوف")
        let task = DailyTask(title: "مهمة باقية")
        let habit = Habit(name: "عادة باقية")
        context.insert(goal)
        context.insert(task)
        context.insert(habit)
        try context.save()

        let links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.linkTask(task.id, toGoalID: goal.id, in: context, links: links)
        _ = DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults)

        let book = LibraryBook(title: "كتاب باقٍ", totalPages: 100, linkedHabitID: habit.id, linkedGoalID: goal.id)
        LibraryPersistence.upsertBook(book, defaults: defaults)
        let course = LearningCourse(title: "دورة باقية", linkedGoalID: goal.id, linkedHabitID: habit.id)
        LearningKnowledgeStore.upsertCourse(course, defaults: defaults)
        let collection = PersonalCollection(title: "مجموعة باقية", linkedGoalID: goal.id)
        CollectionsStore.upsert(collection, defaults: defaults)
        try context.save()

        let currentLinks = try context.fetch(FetchDescriptor<GoalTaskLink>())
        DomainRelationshipService.cleanupForDeletedGoal(id: goal.id, links: currentLinks, in: context, defaults: defaults)
        context.delete(goal)
        try context.save()

        // الأنشطة الأصلية لم تُحذف، والروابط بالهدف المحذوف نُظّفت بالكامل
        XCTAssertEqual((try context.fetch(FetchDescriptor<DailyTask>())).count, 1)
        XCTAssertEqual((try context.fetch(FetchDescriptor<Habit>())).count, 1)
        XCTAssertTrue((try context.fetch(FetchDescriptor<GoalTaskLink>())).isEmpty)
        XCTAssertTrue(DomainRelationshipService.affectedGoalIDs(forHabitID: habit.id, defaults: defaults).isEmpty)
        XCTAssertNil(LibraryPersistence.book(for: book.id, defaults: defaults)?.linkedGoalID)
        XCTAssertEqual(LibraryPersistence.book(for: book.id, defaults: defaults)?.linkedHabitID, habit.id)
        XCTAssertNil(LearningKnowledgeStore.loadCourses(defaults: defaults).first?.linkedGoalID)
        XCTAssertNil(CollectionsStore.loadAll(defaults: defaults).first?.linkedGoalID)
    }

    func testPhase1B_PreventsDuplicateAndOrphanLinks() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.DuplicatesAndOrphans")

        let goal = Goal(title: "هدف سليم")
        let task = DailyTask(title: "مهمة سليمة")
        let habit = Habit(name: "عادة سليمة")
        context.insert(goal)
        context.insert(task)
        context.insert(habit)
        try context.save()

        // منع التكرار عند الإضافة عبر DomainRelationshipService
        var links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertTrue(DomainRelationshipService.linkTask(task.id, toGoalID: goal.id, in: context, links: links))
        links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertFalse(DomainRelationshipService.linkTask(task.id, toGoalID: goal.id, in: context, links: links))

        XCTAssertTrue(DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults))
        XCTAssertFalse(DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults))
        XCTAssertEqual(DomainRelationshipService.linkedHabitIDs(forGoalID: goal.id, defaults: defaults).count, 1)

        // حقن رابط مكرر يدوياً + روابط يتيمة عبر كيانات غير موجودة
        let ghostGoalID = UUID()
        let ghostTaskID = UUID()
        let ghostHabitID = UUID()
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))
        context.insert(GoalTaskLink(goalID: ghostGoalID, taskID: task.id))
        context.insert(GoalTaskLink(goalID: goal.id, taskID: ghostTaskID))
        context.insert(SleepHabitLink(habitID: ghostHabitID, role: .windDown))
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.linkedHabitIDs.append(ghostHabitID)
        }
        try context.save()

        let report = DomainRelationshipService.pruneOrphansAndDuplicates(
            goals: [goal],
            tasks: [task],
            habits: [habit],
            links: try context.fetch(FetchDescriptor<GoalTaskLink>()),
            in: context,
            defaults: defaults
        )
        try context.save()

        XCTAssertEqual(report.removedOrphanTaskGoalLinks, 2)
        XCTAssertEqual(report.removedDuplicateTaskGoalLinks, 1)
        XCTAssertEqual(report.removedOrphanHabitGoalLinks, 1)
        XCTAssertEqual(report.removedOrphanSleepHabitLinks, 1)
        XCTAssertEqual((try context.fetch(FetchDescriptor<GoalTaskLink>())).count, 1)
        XCTAssertEqual(DomainRelationshipService.linkedHabitIDs(forGoalID: goal.id, defaults: defaults), [habit.id])
    }

    func testPhase1B_AffectedGoalIDsAcrossTaskHabitBookCourseFocusAndRoutine() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.AffectedGoalIDs")
        let today = DayKey.today(calendar: .gregorian())

        let goalTask = Goal(title: "هدف المهام")
        let goalHabit = Goal(title: "هدف العادات")
        let goalBook = Goal(title: "هدف القراءة")
        let goalCourse = Goal(title: "هدف التعلّم")
        let task = DailyTask(title: "مهمة تركيز")
        let habit = Habit(name: "عادة روتين")
        habit.createdDayKey = today.rawValue

        context.insert(goalTask)
        context.insert(goalHabit)
        context.insert(goalBook)
        context.insert(goalCourse)
        context.insert(task)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.linkTask(task.id, toGoalID: goalTask.id, in: context, links: links)
        _ = DomainRelationshipService.linkHabit(habit.id, toGoalID: goalHabit.id, defaults: defaults)
        try context.save()

        let book = LibraryBook(title: "كتاب", totalPages: 100, linkedHabitID: habit.id, linkedGoalID: goalBook.id)
        LibraryPersistence.upsertBook(book, defaults: defaults)
        let lesson = LearningLesson(title: "درس 1", durationMinutes: 15)
        let course = LearningCourse(title: "دورة", lessons: [lesson], linkedGoalID: goalCourse.id, linkedHabitID: habit.id)
        LearningKnowledgeStore.upsertCourse(course, defaults: defaults)
        let step = RoutineStep(title: "خطوة", durationMinutes: 5, linkedHabitID: habit.id)
        let routine = Routine(title: "روتين", kind: .morning, steps: [step])

        let (_, focusOut) = ActivityProgressEngine.recordFocusSession(
            title: "تركيز مشترك",
            durationMinutes: 25,
            linkedTaskID: task.id,
            linkedHabitID: habit.id,
            in: context,
            defaults: defaults
        )
        XCTAssertEqual(Set(focusOut.affectedGoalIDs), Set([goalTask.id, goalHabit.id]))

        let readOut = ActivityProgressEngine.recordReadingSession(
            bookID: book.id,
            habit: habit,
            pagesRead: 10,
            fromPage: 1,
            toPage: 10,
            durationSeconds: 300,
            isDigital: false,
            on: today,
            in: context,
            defaults: defaults
        )
        XCTAssertEqual(Set(readOut.affectedGoalIDs), Set([goalBook.id, goalHabit.id]))

        let learnOut = ActivityProgressEngine.toggleLearningLesson(lesson.id, in: course.id, defaults: defaults)
        XCTAssertEqual(Set(learnOut.outcome.affectedGoalIDs), Set([goalCourse.id, goalHabit.id]))

        let routineOut = ActivityProgressEngine.toggleRoutineStep(step.id, in: routine, habits: [habit], on: today, in: context, defaults: defaults)
        XCTAssertEqual(routineOut.outcome.affectedGoalIDs, [goalHabit.id])
    }

    func testPhase1B_ActivityCompletionDoesNotMarkGoalCompletedOrInflateUnrelatedCriteria() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.CriteriaSeparation")
        let today = DayKey.today(calendar: .gregorian())

        let goal = Goal(title: "هدف بمعيار رقمي ومعلم")
        let task = DailyTask(title: "مهمة داعمة")
        context.insert(goal)
        context.insert(task)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 100, currentValue: 0, unit: "كم")
            ext.milestones = [GoalMilestone(title: "معلم رئيسي")]
        }
        try context.save()

        let links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.linkTask(task.id, toGoalID: goal.id, in: context, links: links)
        try context.save()

        // إكمال المهمة الوحيدة المرتبطة بالهدف لا يكمل الهدف ولا يغيّر الهدف الرقمي أو المعلم
        let outcome = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        XCTAssertEqual(outcome.affectedGoalIDs, [goal.id])
        XCTAssertFalse(goal.isCompleted)
        XCTAssertNil(goal.completedAt)

        let extAfter = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
        XCTAssertEqual(extAfter.target?.currentValue, 0)
        XCTAssertFalse(extAfter.milestones[0].isCompleted)

        let weighted = GoalIntelligenceEngine.weightedFraction(
            for: goal,
            tasks: [task],
            links: try context.fetch(FetchDescriptor<GoalTaskLink>()),
            habits: [],
            extended: extAfter,
            today: today,
            defaults: defaults
        )
        // فقط وزن المهام ينعكس جزئياً، بينما الهدف الرقمي (0/100) والمعلم (0/1) يبقيان صفراً
        XCTAssertLessThan(weighted, 0.5)
    }

    func testPhase1B_ReRecordingSameEventDoesNotDuplicateGoalImpact() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1B.NoDuplicateImpact")
        let today = DayKey.today(calendar: .gregorian())

        let goal = Goal(title: "إنهاء كتاب")
        context.insert(goal)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 200, currentValue: 0, unit: "صفحة")
        }
        let book = LibraryBook(title: "كتاب تقني", totalPages: 200, linkedGoalID: goal.id)
        LibraryPersistence.upsertBook(book, defaults: defaults)
        try context.save()

        let sessionID = UUID()
        let first = ActivityProgressEngine.recordReadingSession(
            sessionID: sessionID,
            bookID: book.id,
            habit: nil,
            pagesRead: 20,
            fromPage: 1,
            toPage: 20,
            durationSeconds: 900,
            isDigital: false,
            on: today,
            in: context,
            defaults: defaults
        )
        let second = ActivityProgressEngine.recordReadingSession(
            sessionID: sessionID,
            bookID: book.id,
            habit: nil,
            pagesRead: 20,
            fromPage: 1,
            toPage: 20,
            durationSeconds: 900,
            isDigital: false,
            on: today,
            in: context,
            defaults: defaults
        )

        XCTAssertEqual(first.xpAwarded, 15)
        XCTAssertEqual(second.xpAwarded, 0)
        let ext = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
        XCTAssertEqual(ext.target?.currentValue, 20)
        XCTAssertEqual(ext.history.count, 1)
    }

    // MARK: - Phase 1C-A: Habit Intelligence

    func testPhase1CA_SupportsDailyScheduledAndFlexibleWeeklyHabits() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CA.Schedules")
        let cal = Calendar.gregorian()
        // اختيار يوم خميس (weekday == 5) بحيث يكون الأسبوع يحتوي أياماً سابقة
        let comps = DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0) // Thursday
        let thursdayDate = cal.date(from: comps)!
        let today = DayKey(date: thursdayDate, calendar: cal)
        let startDay = today.adding(days: -13)

        // 1. عادة يومية
        let dailyHabit = Habit(name: "شرب الماء", targetWeekdays: [1, 2, 3, 4, 5, 6, 7], createdAt: startDay.date())
        dailyHabit.createdDayKey = startDay.rawValue
        context.insert(dailyHabit)
        dailyHabit.seedInitialSchedulePeriod(in: context)

        // 2. عادة بأيام محددة (الأحد، الثلاثاء، الخميس: 1, 3, 5)
        let weekdayHabit = Habit(name: "تمرين القوة", targetWeekdays: [1, 3, 5], createdAt: startDay.date())
        weekdayHabit.createdDayKey = startDay.rawValue
        context.insert(weekdayHabit)
        weekdayHabit.seedInitialSchedulePeriod(in: context)
        // إنجاز أيام الأحد والثلاثاء من هذا الأسبوع
        HabitLogService.insertLog(for: weekdayHabit, on: today.adding(days: -4), in: context) // Sunday
        HabitLogService.insertLog(for: weekdayHabit, on: today.adding(days: -2), in: context) // Tuesday

        // 3. عادة أسبوعية مرنة (3 مرات أسبوعياً دون أيام ثابتة)
        let flexibleHabit = Habit(name: "قراءة حرة", targetWeekdays: [1, 2, 3, 4, 5, 6, 7], createdAt: startDay.date())
        flexibleHabit.createdDayKey = startDay.rawValue
        context.insert(flexibleHabit)
        flexibleHabit.seedInitialSchedulePeriod(in: context)
        HabitSmartPersistence.updateProfile(for: flexibleHabit.id, defaults: defaults) { p in
            p.scheduleCadence = .flexibleWeekly
            p.weeklyTargetCount = 3
        }
        // إنجاز 3 مرات في أيام متفرقة من هذا الأسبوع
        HabitLogService.insertLog(for: flexibleHabit, on: today.adding(days: -4), in: context)
        HabitLogService.insertLog(for: flexibleHabit, on: today.adding(days: -3), in: context)
        HabitLogService.insertLog(for: flexibleHabit, on: today.adding(days: -1), in: context)
        try context.save()

        let dailyReport = HabitSmartEngine.analyze(habit: dailyHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(dailyReport.schedule.kind, .daily)

        let weekdayReport = HabitSmartEngine.analyze(habit: weekdayHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(weekdayReport.schedule.kind, .scheduledWeekdays([1, 3, 5]))
        // يوم الأربعاء (أمس) كان يوم راحة، فلا يظهر ضمن المجدول الفائت ولا يقلل التزام الأسبوع الحالي
        XCTAssertFalse(weekdayHabit.isScheduled(on: today.adding(days: -1)))

        let flexReport = HabitSmartEngine.analyze(habit: flexibleHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(flexReport.schedule.kind, .flexibleWeekly(targetCount: 3))
        XCTAssertEqual(flexReport.schedule.weeklyDoneCount, 3)
        XCTAssertTrue(flexReport.schedule.weeklyTargetMet)

        // العادة المرنة التي حققت هدف الأسبوع لا تُصنّف ضمن habitsAtRisk
        let risks = HabitSmartEngine.habitsAtRisk(from: [flexibleHabit], today: today, defaults: defaults)
        XCTAssertTrue(risks.isEmpty)
    }

    func testPhase1CA_MinimumAcceptableCueContextAndObservedBestWindow() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CA.Context")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -10)

        let habit = Habit(
            name: "تعلّم البرمجة",
            createdAt: startDay.date(),
            reminderMinutes: 20 * 60, // تذكير مسائي 8:00 م
            identity: "متعلم مستمر",
            cue: "بعد قهوة الصباح",
            minimumVersion: "قراءة صفحة واحدة"
        )
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        HabitSmartPersistence.updateProfile(for: habit.id, defaults: defaults) { p in
            p.contextTag = "المكتب المنزلي"
            p.preferredTimeWindow = .morning
        }
        try context.save()

        // تسجيل 4 إنجازات فعلية صباحاً (الساعة 8:30 ص) عبر ActivityProgressEngine
        for offset in 1...4 {
            let day = today.adding(days: -offset)
            let morningDate = cal.date(bySettingHour: 8, minute: 30, second: 0, of: day.date())!
            _ = ActivityProgressEngine.markHabitCompleted(
                habit,
                on: day,
                source: "test",
                in: context,
                defaults: defaults,
                now: morningDate
            )
        }

        let report = HabitSmartEngine.analyze(habit: habit, allHabits: [habit], today: today, calendar: cal, defaults: defaults)
        XCTAssertTrue(report.minimumAcceptable.hasExplicitMinimumVersion)
        XCTAssertEqual(report.minimumAcceptable.minimumText, "قراءة صفحة واحدة")
        XCTAssertTrue(report.triggerContext.hasCue)
        XCTAssertTrue(report.triggerContext.hasContextTag)
        XCTAssertEqual(report.triggerContext.observedBestWindow, .morning)
        XCTAssertEqual(report.triggerContext.observedWindowSampleCount, 4)
        XCTAssertEqual(report.triggerContext.reminderMatchesObservedWindow, false)
        XCTAssertTrue(report.suggestions.contains { $0.kind == .adjustReminderToObservedWindow })
    }

    func testPhase1CA_MultiWindowConsistencyAndMaturityWithoutRelyingOnlyOnStreak() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CA.Maturity")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -20)

        let habit = Habit(name: "مشي سريع", createdAt: startDay.date())
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)

        // إنجاز 14 يوماً متتالياً، ثم تفويت يوم أمس فقط، مع يومين متوقفين سابقاً
        for offset in 2...15 {
            HabitLogService.insertLog(for: habit, on: today.adding(days: -offset), in: context)
        }
        habit.skip(day: today.adding(days: -17), in: context)
        try context.save()

        let report = HabitSmartEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        // السلسلة الحالية تصفّرت بسبب تفويت أمس، لكن القوة والالتزام خلال 30 يوماً يبقيان مرتفعين
        XCTAssertEqual(report.maturity.currentStreak, 0)
        XCTAssertEqual(report.maturity.bestStreak, 14)
        XCTAssertGreaterThan(report.maturity.strengthPercent, 45)
        XCTAssertGreaterThan(report.consistency.rate30Days, 0.65)
        XCTAssertGreaterThanOrEqual(report.consistency.pausedDays30Days, 1)
        XCTAssertTrue(report.maturity.isHeuristicEstimate)
        XCTAssertNotEqual(report.maturity.stage, .insufficientData)
    }

    func testPhase1CA_InsufficientDataAndRepeatedExecutionAreSafeAndDeterministic() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CA.Insufficient")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)

        let newHabit = Habit(name: "تدوين اليوميات", createdAt: today.date())
        newHabit.createdDayKey = today.rawValue
        context.insert(newHabit)
        newHabit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let firstAnalysis = HabitSmartEngine.analyze(habit: newHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertNil(firstAnalysis.triggerContext.observedBestWindow)
        XCTAssertEqual(firstAnalysis.consistency.trend, .insufficientData)
        XCTAssertEqual(firstAnalysis.maturity.stage, .insufficientData)
        XCTAssertEqual(firstAnalysis.suggestions.map(\.kind), [.keepLoggingForInsights])

        // تكرار التحليل وتكرار إكمال اليوم لا يغير النتيجة ولا يضاعف السجلات
        let morningDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: today.date())!
        let out1 = ActivityProgressEngine.markHabitCompleted(newHabit, on: today, source: "app", in: context, defaults: defaults, now: morningDate)
        let out2 = ActivityProgressEngine.markHabitCompleted(newHabit, on: today, source: "widget", in: context, defaults: defaults, now: morningDate)
        XCTAssertEqual(out1.xpAwarded, RewardEngine.xpPerHabitLog)
        XCTAssertEqual(out2.xpAwarded, 0)

        let reportA = HabitSmartEngine.analyze(habit: newHabit, today: today, calendar: cal, defaults: defaults)
        let reportB = HabitSmartEngine.analyze(habit: newHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(reportA, reportB)
    }

    // MARK: - Phase 1C-B: Recovery Intelligence

    func testPhase1CB_DailyHabitSingleMissIsAtRiskNotFailure() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.DailySingleMiss")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -6)

        let habit = Habit(name: "قراءة المساء", createdAt: startDay.date())
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        for offset in 2...6 {
            HabitLogService.insertLog(for: habit, on: today.adding(days: -offset), in: context)
        }
        try context.save()

        // فات أمس فقط واليوم لا يزال متاحاً -> تحذير مبكر (atRisk) وليس فشلاً
        let report = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .atRisk)
        XCTAssertEqual(report.lapseSeverity, .short)
        XCTAssertEqual(report.consecutiveMissedExpected, 1)
        XCTAssertNotNil(report.plan)
        XCTAssertTrue(report.plan?.isRecommendationOnly == true)
    }

    func testPhase1CB_RestDayAndPauseDoNotTriggerLapse() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.RestAndPause")
        let cal = Calendar.gregorian()
        // الخميس (weekday == 5)
        let thursdayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!
        let today = DayKey(date: thursdayDate, calendar: cal)
        let startDay = today.adding(days: -10)

        // عادة بأيام محددة (الأحد، الثلاثاء، الخميس: 1, 3, 5) -> الأربعاء يوم راحة
        let weekdayHabit = Habit(name: "جري", targetWeekdays: [1, 3, 5], createdAt: startDay.date())
        weekdayHabit.createdDayKey = startDay.rawValue
        context.insert(weekdayHabit)
        weekdayHabit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: weekdayHabit, on: today.adding(days: -9), in: context) // الثلاثاء السابق
        HabitLogService.insertLog(for: weekdayHabit, on: today.adding(days: -7), in: context) // الخميس السابق
        HabitLogService.insertLog(for: weekdayHabit, on: today.adding(days: -4), in: context) // الأحد
        HabitLogService.insertLog(for: weekdayHabit, on: today.adding(days: -2), in: context) // الثلاثاء

        // عادة متوقفة مؤقتاً (Pause) خلال آخر 4 أيام
        let pausedHabit = Habit(name: "تمارين إضافية", createdAt: startDay.date())
        pausedHabit.createdDayKey = startDay.rawValue
        context.insert(pausedHabit)
        pausedHabit.seedInitialSchedulePeriod(in: context)
        for offset in 5...8 {
            HabitLogService.insertLog(for: pausedHabit, on: today.adding(days: -offset), in: context)
        }
        pausedHabit.pause(from: today.adding(days: -4), in: context)
        try context.save()

        let weekdayReport = HabitRecoveryEngine.analyze(habit: weekdayHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(weekdayReport.state, .onTrack)
        XCTAssertEqual(weekdayReport.consecutiveMissedExpected, 0)

        let pausedReport = HabitRecoveryEngine.analyze(habit: pausedHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(pausedReport.state, .paused)
        XCTAssertTrue(pausedReport.isTodayRestOrPaused)
        XCTAssertNil(pausedReport.plan)
    }

    func testPhase1CB_FlexibleWeeklyHabitRespectsWeeklyQuota() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.FlexibleWeekly")
        let cal = Calendar.gregorian()
        let thursdayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!
        let today = DayKey(date: thursdayDate, calendar: cal)
        let startDay = today.adding(days: -20)

        let flexHabit = Habit(name: "مراجعة أسبوعية", createdAt: startDay.date())
        flexHabit.createdDayKey = startDay.rawValue
        context.insert(flexHabit)
        flexHabit.seedInitialSchedulePeriod(in: context)
        HabitSmartPersistence.updateProfile(for: flexHabit.id, defaults: defaults) { p in
            p.scheduleCadence = .flexibleWeekly
            p.weeklyTargetCount = 3
        }
        // الأسبوع الماضي مكتمل (3 مرات) وهذا الأسبوع منجز 3 مرات رغم وجود أيام بدون تسجيل
        HabitLogService.insertLog(for: flexHabit, on: today.adding(days: -11), in: context)
        HabitLogService.insertLog(for: flexHabit, on: today.adding(days: -9), in: context)
        HabitLogService.insertLog(for: flexHabit, on: today.adding(days: -7), in: context)
        HabitLogService.insertLog(for: flexHabit, on: today.adding(days: -4), in: context)
        HabitLogService.insertLog(for: flexHabit, on: today.adding(days: -3), in: context)
        HabitLogService.insertLog(for: flexHabit, on: today.adding(days: -1), in: context)
        try context.save()

        let report = HabitRecoveryEngine.analyze(habit: flexHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .onTrack)
        XCTAssertEqual(report.lapseSeverity, .none)
        XCTAssertNil(report.plan)
    }

    func testPhase1CB_ScheduledWeekdaysHabitIgnoresUnscheduledDays() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.ScheduledWeekdays")
        let cal = Calendar.gregorian()
        let thursdayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!
        let today = DayKey(date: thursdayDate, calendar: cal)
        let startDay = today.adding(days: -14)

        // الأيام المجدولة: الأحد (1) والثلاثاء (3) والخميس (5)
        let habit = Habit(name: "سباحة", targetWeekdays: [1, 3, 5], createdAt: startDay.date())
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        // فات الأحد والثلاثاء (2 مجدول فقط)، بينما الإثنين والأربعاء أيام راحة لا تُحسب
        HabitLogService.insertLog(for: habit, on: today.adding(days: -7), in: context) // الخميس السابق
        try context.save()

        let report = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .missed)
        XCTAssertEqual(report.consecutiveMissedExpected, 2)
        XCTAssertEqual(report.lapseSeverity, .short)
    }

    func testPhase1CB_DistinguishesShortAndExtendedLapses() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.ShortVsExtended")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -14)

        let shortHabit = Habit(name: "تمدد", createdAt: startDay.date())
        shortHabit.createdDayKey = startDay.rawValue
        context.insert(shortHabit)
        shortHabit.seedInitialSchedulePeriod(in: context)
        for offset in 3...10 {
            HabitLogService.insertLog(for: shortHabit, on: today.adding(days: -offset), in: context)
        }

        let extendedHabit = Habit(name: "تدوين", createdAt: startDay.date())
        extendedHabit.createdDayKey = startDay.rawValue
        context.insert(extendedHabit)
        extendedHabit.seedInitialSchedulePeriod(in: context)
        for offset in 6...12 {
            HabitLogService.insertLog(for: extendedHabit, on: today.adding(days: -offset), in: context)
        }
        try context.save()

        let shortReport = HabitRecoveryEngine.analyze(habit: shortHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(shortReport.state, .missed)
        XCTAssertEqual(shortReport.lapseSeverity, .short)
        XCTAssertEqual(shortReport.consecutiveMissedExpected, 2)

        let extendedReport = HabitRecoveryEngine.analyze(habit: extendedHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(extendedReport.state, .recoverySuggested)
        XCTAssertEqual(extendedReport.lapseSeverity, .extended)
        XCTAssertEqual(extendedReport.consecutiveMissedExpected, 5)
        XCTAssertTrue(extendedReport.plan?.actions.contains {
            if case .softenTargetTemporarily = $0.kind { return true }
            return false
        } == true)
    }

    func testPhase1CB_DetectsReturnAndTracksRecoveryToRecovered() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.ReturnAndRecovered")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -15)

        let habit = Habit(name: "مشي", createdAt: startDay.date(), minimumVersion: "مشي 5 دقائق")
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        // التزام سابق ثم انقطاع 4 أيام (-7..-4) ثم عودة يوم -1 واليوم (إنجازان بعد الانقطاع)
        for offset in 8...14 {
            HabitLogService.insertLog(for: habit, on: today.adding(days: -offset), in: context)
        }
        HabitLogService.insertLog(for: habit, on: today.adding(days: -1), in: context)
        HabitLogService.insertLog(for: habit, on: today, in: context)
        try context.save()

        let recoveringReport = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(recoveringReport.state, .recovering)
        XCTAssertNotNil(recoveringReport.metrics.recoveryTimeDays)

        // إضافة إنجاز ثالث بعد الانقطاع (يوم -2) يحقق معيار الاستعادة الكاملة
        HabitLogService.insertLog(for: habit, on: today.adding(days: -2), in: context)
        try context.save()

        let recoveredReport = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(recoveredReport.state, .recovered)
        XCTAssertNil(recoveredReport.plan)
        XCTAssertEqual(recoveredReport.metrics.recoverySuccessRate, 1.0)
    }

    func testPhase1CB_RecoveryPlanSurfacesMinimumVersionWithoutMutatingHabit() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.MinimumVersionPlan")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -10)

        let habit = Habit(
            name: "مذاكرة الإنجليزية",
            targetWeekdays: [1, 2, 3, 4, 5, 6, 7],
            createdAt: startDay.date(),
            reminderMinutes: 21 * 60,
            cue: "بعد العشاء",
            minimumVersion: "مراجعة 5 كلمات فقط"
        )
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        for offset in 5...9 {
            HabitLogService.insertLog(for: habit, on: today.adding(days: -offset), in: context)
        }
        try context.save()

        let report = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .recoverySuggested)
        XCTAssertEqual(report.plan?.firstActionStep, "مراجعة 5 كلمات فقط")
        XCTAssertTrue(report.plan?.isRecommendationOnly == true)

        // محرك التعافي لم يعدّل جدول العادة أو وقت التذكير أو النسخة المصغرة
        XCTAssertEqual(habit.targetWeekdays, [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(habit.reminderMinutes, 21 * 60)
        XCTAssertEqual(habit.minimumVersion, "مراجعة 5 كلمات فقط")
    }

    func testPhase1CB_InsufficientDataSuppressesMetricsAndLapseJudgment() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.InsufficientData")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)

        let brandNewHabit = Habit(name: "عادة جديدة اليوم", createdAt: today.date())
        brandNewHabit.createdDayKey = today.rawValue
        context.insert(brandNewHabit)
        brandNewHabit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let report = HabitRecoveryEngine.analyze(habit: brandNewHabit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .insufficientData)
        XCTAssertFalse(report.metrics.hasSufficientData)
        XCTAssertNil(report.metrics.recoveryTimeDays)
        XCTAssertNil(report.metrics.recoverySuccessRate)
        XCTAssertNil(report.metrics.missedOpportunities)
        XCTAssertNil(report.metrics.consistencyAfterRecovery)
        XCTAssertNil(report.plan)
    }

    func testPhase1CB_RepeatedAnalysisIsPureAndDeterministic() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.Deterministic")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -12)

        let habit = Habit(name: "تأمل", createdAt: startDay.date())
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        for offset in 4...10 {
            HabitLogService.insertLog(for: habit, on: today.adding(days: -offset), in: context)
        }
        try context.save()

        let first = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        let second = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)
        XCTAssertEqual(first, second)
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).isEmpty)
        XCTAssertTrue(ActivityLedgerPersistence.loadTransactions(defaults: defaults).isEmpty)
    }

    func testPhase1CB_DoesNotAlterXPOrStreak() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CB.NoXPOrStreakMutation")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let startDay = today.adding(days: -8)

        let habit = Habit(name: "قراءة", createdAt: startDay.date())
        habit.createdDayKey = startDay.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        for offset in 3...6 {
            _ = ActivityProgressEngine.markHabitCompleted(
                habit,
                on: today.adding(days: -offset),
                source: "test",
                in: context,
                defaults: defaults
            )
        }
        try context.save()

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let rewardsBefore = RewardEngine.evaluate(habits: [habit], tasks: [], goals: [], today: today, defaults: defaults).totalXP
        let streakBefore = habit.currentStreak(today: today)
        let bestStreakBefore = habit.bestStreak(today: today)

        _ = HabitRecoveryEngine.analyze(habit: habit, today: today, calendar: cal, defaults: defaults)

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(RewardEngine.evaluate(habits: [habit], tasks: [], goals: [], today: today, defaults: defaults).totalXP, rewardsBefore)
        XCTAssertEqual(habit.currentStreak(today: today), streakBefore)
        XCTAssertEqual(habit.bestStreak(today: today), bestStreakBefore)
    }

    // MARK: - Phase 1C-C: Goal Intelligence Engine

    func testPhase1CC_NumericGoalOnTrackWithVelocityAndForecast() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.NumericOnTrack")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!
        let created = cal.date(byAdding: .day, value: -9, to: now)! // 10 days elapsed
        let targetDate = cal.date(byAdding: .day, value: 10, to: now)! // 20 days total

        let goal = Goal(title: "قراءة 20 كتاباً", targetDate: targetDate, createdAt: created)
        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 20, currentValue: 10, unit: "كتاب"),
            history: [
                GoalHistoryEvent(title: "إنهاء 5 كتب", date: cal.date(byAdding: .day, value: -5, to: now)!),
                GoalHistoryEvent(title: "إنهاء 10 كتب", date: cal.date(byAdding: .day, value: -1, to: now)!)
            ]
        )

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.measurementKind, .numericTarget)
        XCTAssertEqual(report.state, .onTrack)
        XCTAssertEqual(report.actualProgress ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(report.expectedProgress ?? -1, 0.5, accuracy: 0.05)
        XCTAssertNotNil(report.progressVelocity)
        XCTAssertNotNil(report.estimatedCompletionDate)
        XCTAssertEqual(report.goalHealth, .healthy)
    }

    func testPhase1CC_NumericGoalBehindSchedule() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.NumericBehind")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!
        let created = cal.date(byAdding: .day, value: -14, to: now)! // 15 days elapsed
        let targetDate = cal.date(byAdding: .day, value: 5, to: now)! // 20 days total -> expected 75%

        let goal = Goal(title: "توفير مبلغ", targetDate: targetDate, createdAt: created)
        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 1000, currentValue: 200, unit: "ريال"), // 20% actual
            history: [
                GoalHistoryEvent(title: "إيداع أول", date: cal.date(byAdding: .day, value: -10, to: now)!),
                GoalHistoryEvent(title: "إيداع ثانٍ", date: cal.date(byAdding: .day, value: -2, to: now)!)
            ]
        )

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .behindSchedule)
        XCTAssertEqual(report.deadlineRisk, .high)
        XCTAssertTrue(report.recommendations.contains { $0.kind == .reviewDeadline })
    }

    func testPhase1CC_GoalWithoutTargetDateHasNilExpectedProgressAndUnknownDeadlineRisk() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.NoDeadline")
        let cal = Calendar.gregorian()
        let now = Date.now
        let created = cal.date(byAdding: .day, value: -6, to: now)!

        let goal = Goal(title: "تطوير مشروع جانبي", targetDate: nil, createdAt: created)
        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 4, unit: "وحدة"),
            history: [
                GoalHistoryEvent(title: "وحدة 1", date: cal.date(byAdding: .day, value: -4, to: now)!),
                GoalHistoryEvent(title: "وحدة 4", date: cal.date(byAdding: .day, value: -1, to: now)!)
            ]
        )

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertNil(report.expectedProgress)
        XCTAssertEqual(report.deadlineRisk, .unknown)
        XCTAssertEqual(report.state, .onTrack)
    }

    func testPhase1CC_GoalWithoutTargetValueSeparatesSupportSignals() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CC.NoTargetValue")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(title: "تحسين التنظيم", createdAt: cal.date(byAdding: .day, value: -4, to: now)!)
        let task = DailyTask(title: "ترتيب المكتب", day: now)
        task.isDone = true
        task.completedAt = now
        context.insert(goal)
        context.insert(task)
        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)
        context.insert(link)
        try context.save()

        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            tasks: [task],
            links: [link],
            extended: GoalExtendedData(),
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.measurementKind, .taskSupported)
        // إكمال المهمة لا يُحتسب كنسبة إنجاز مباشرة للهدف
        XCTAssertNil(report.actualProgress)
        XCTAssertEqual(report.taskSummary.completedCount, 1)
        XCTAssertTrue(report.recommendations.contains { $0.kind == .clarifyCompletionCriteria })
    }

    func testPhase1CC_MilestoneBasedGoalTracksNextMilestone() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.Milestones")
        let cal = Calendar.gregorian()
        let now = Date.now
        let created = cal.date(byAdding: .day, value: -5, to: now)!

        let m1 = GoalMilestone(title: "التخطيط", isCompleted: true, completedAt: cal.date(byAdding: .day, value: -3, to: now))
        let m2 = GoalMilestone(title: "التنفيذ", isCompleted: false)
        let goal = Goal(title: "إطلاق دورة", createdAt: created)
        let ext = GoalExtendedData(milestones: [m1, m2])

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.measurementKind, .milestoneBased)
        XCTAssertEqual(report.milestoneSummary?.completedCount, 1)
        XCTAssertEqual(report.nextMilestone?.id, m2.id)
        XCTAssertEqual(report.actualProgress ?? -1, 0.5, accuracy: 0.001)
    }

    func testPhase1CC_MilestoneCustomWeightsAffectWeightedProgress() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.MilestoneWeights")
        let cal = Calendar.gregorian()
        let now = Date.now

        let m1 = GoalMilestone(title: "تحضير بسيط", isCompleted: true, completedAt: now)
        let m2 = GoalMilestone(title: "المشروع الأساسي", isCompleted: false)
        let goal = Goal(title: "شهادة احترافية", createdAt: cal.date(byAdding: .day, value: -4, to: now)!)
        let ext = GoalExtendedData(milestones: [m1, m2])

        // المرحلة الأولى وزنها 1 والمرحلة الثانية وزنها 3 -> الإنجاز 1/4 = 0.25
        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            extended: ext,
            milestoneWeights: [m1.id: 1.0, m2.id: 3.0],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.milestoneSummary?.usesCustomWeights, true)
        XCTAssertEqual(report.actualProgress ?? -1, 0.25, accuracy: 0.001)
    }

    func testPhase1CC_CompletedGoalReflectsTrueCompletion() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.Completed")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(title: "هدف مكتمل", createdAt: cal.date(byAdding: .day, value: -10, to: now)!)
        goal.status = .completed
        goal.completedAt = now

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: GoalExtendedData(), now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .completed)
        XCTAssertEqual(report.actualProgress ?? -1, 1.0, accuracy: 0.001)
        XCTAssertEqual(report.goalHealth, .completed)
        XCTAssertEqual(report.deadlineRisk, .none)
        XCTAssertTrue(report.recommendations.isEmpty)
    }

    func testPhase1CC_PausedGoalIsNeverStalledOrOverdue() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.Paused")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(
            title: "هدف متوقف",
            targetDate: cal.date(byAdding: .day, value: -5, to: now),
            createdAt: cal.date(byAdding: .day, value: -30, to: now)!
        )
        goal.status = .paused

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: GoalExtendedData(), now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .paused)
        XCTAssertEqual(report.goalHealth, .paused)
        XCTAssertTrue(report.recommendations.isEmpty)
    }

    func testPhase1CC_OverdueGoalIsOverdueDistinctFromStalled() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.Overdue")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(
            title: "هدف منتهي الموعد",
            targetDate: cal.date(byAdding: .day, value: -2, to: now),
            createdAt: cal.date(byAdding: .day, value: -10, to: now)!
        )
        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 6, unit: "فصل"),
            history: [GoalHistoryEvent(title: "تقدم حديث", date: cal.date(byAdding: .day, value: -1, to: now)!)]
        )

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.state, .overdue)
        XCTAssertEqual(report.deadlineRisk, .overdue)
        XCTAssertNotEqual(report.state, .stalled)
    }

    func testPhase1CC_GoalWithoutLinkedActivityWorksCleanly() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.NoActivity")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(title: "هدف مستقل", createdAt: cal.date(byAdding: .day, value: -2, to: now)!)
        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: GoalExtendedData(), now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.measurementKind, .completionBased)
        XCTAssertEqual(report.linkedActivitySummary.totalUniqueEvents, 0)
        XCTAssertNil(report.estimatedCompletionDate)
    }

    func testPhase1CC_GoalLinkedToMultipleTasksAndHabits() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CC.MultiTasksAndHabits")
        let cal = Calendar.gregorian()
        let now = Date.now
        let today = DayKey(date: now, calendar: cal)

        let goal = Goal(title: "اللياقة البدنية", createdAt: cal.date(byAdding: .day, value: -10, to: now)!)
        let task1 = DailyTask(title: "شراء حذاء", day: now)
        task1.isDone = true
        task1.completedAt = now
        let task2 = DailyTask(title: "تسجيل نادٍ", day: cal.date(byAdding: .day, value: -3, to: now)!) // متأخرة
        let habit1 = Habit(name: "مشي", createdAt: cal.date(byAdding: .day, value: -8, to: now)!)
        habit1.createdDayKey = today.adding(days: -8).rawValue
        let habit2 = Habit(name: "تمارين إطالة", createdAt: cal.date(byAdding: .day, value: -8, to: now)!)
        habit2.createdDayKey = today.adding(days: -8).rawValue

        context.insert(goal)
        context.insert(task1)
        context.insert(task2)
        context.insert(habit1)
        context.insert(habit2)
        habit1.seedInitialSchedulePeriod(in: context)
        habit2.seedInitialSchedulePeriod(in: context)
        let l1 = GoalTaskLink(goalID: goal.id, taskID: task1.id)
        let l2 = GoalTaskLink(goalID: goal.id, taskID: task2.id)
        context.insert(l1)
        context.insert(l2)
        try context.save()

        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 30, currentValue: 10, unit: "جلسة"),
            linkedHabitIDs: [habit1.id, habit2.id]
        )

        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            tasks: [task1, task2],
            links: [l1, l2],
            habits: [habit1, habit2],
            extended: ext,
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.taskSummary.totalCount, 2)
        XCTAssertEqual(report.taskSummary.overdueCount, 1)
        XCTAssertEqual(report.habitSummary.linkedHabitCount, 2)
        XCTAssertEqual(report.overdueTasks, [task2.id])
    }

    func testPhase1CC_DeduplicatesActivityEventsByEventKey() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CC.DedupEvents")
        let cal = Calendar.gregorian()
        let now = Date.now
        let today = DayKey(date: now, calendar: cal)

        let goal = Goal(title: "إتقان اللغة", createdAt: cal.date(byAdding: .day, value: -5, to: now)!)
        let task = DailyTask(title: "مهمة واحدة", day: now)
        context.insert(goal)
        context.insert(task)
        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)
        context.insert(link)
        try context.save()

        let dupEvent1 = ActivityEvent(eventKey: "task:\(task.id.uuidString)", domain: .task, title: task.title, dayKey: today.rawValue, timestamp: now, entityID: task.id)
        let dupEvent2 = ActivityEvent(eventKey: "task:\(task.id.uuidString)", domain: .task, title: task.title, dayKey: today.rawValue, timestamp: now, entityID: task.id)
        ActivityLedgerPersistence.saveEvents([dupEvent1, dupEvent2], defaults: defaults)

        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            tasks: [task],
            links: [link],
            extended: GoalExtendedData(),
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.linkedActivitySummary.totalUniqueEvents, 1)
    }

    func testPhase1CC_UnlinkingActivityPreservesGoalAndActivity() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CC.UnlinkPreserves")

        let goal = Goal(title: "هدف مرتبط")
        let task = DailyTask(title: "مهمة باقية")
        let habit = Habit(name: "عادة باقية")
        context.insert(goal)
        context.insert(task)
        context.insert(habit)
        try context.save()

        let links = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.linkTask(task.id, toGoalID: goal.id, in: context, links: links)
        _ = DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults)
        try context.save()

        let currentLinks = try context.fetch(FetchDescriptor<GoalTaskLink>())
        _ = DomainRelationshipService.unlinkTask(task.id, fromGoalID: goal.id, in: context, links: currentLinks)
        _ = DomainRelationshipService.unlinkHabit(habit.id, fromGoalID: goal.id, defaults: defaults)
        try context.save()

        let remainingLinks = try context.fetch(FetchDescriptor<GoalTaskLink>())
        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            tasks: [task],
            links: remainingLinks,
            habits: [habit],
            defaults: defaults
        )
        XCTAssertEqual(report.taskSummary.totalCount, 0)
        XCTAssertEqual(report.habitSummary.linkedHabitCount, 0)
        XCTAssertEqual((try context.fetch(FetchDescriptor<Goal>())).count, 1)
        XCTAssertEqual((try context.fetch(FetchDescriptor<DailyTask>())).count, 1)
        XCTAssertEqual((try context.fetch(FetchDescriptor<Habit>())).count, 1)
    }

    func testPhase1CC_InsufficientDataSuppressesMisleadingForecast() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.InsufficientForecast")
        let cal = Calendar.gregorian()
        let now = Date.now

        // هدف أُنشئ اليوم وبقيمة صغيرة جداً -> لا يظهر توقع زمني مضلل
        let goal = Goal(title: "هدف جديد", targetDate: cal.date(byAdding: .day, value: 30, to: now), createdAt: now)
        let ext = GoalExtendedData(target: GoalMeasurableTarget(targetValue: 100, currentValue: 1, unit: "صفحة"))

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertNil(report.progressVelocity)
        XCTAssertNil(report.estimatedCompletionDate)
    }

    func testPhase1CC_ShortInactivityDoesNotClassifyAsStalled() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.ShortInactivity")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(title: "هدف نشط", createdAt: cal.date(byAdding: .day, value: -5, to: now)!)
        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 2, unit: "أجزاء"),
            history: [GoalHistoryEvent(title: "تقدم", date: cal.date(byAdding: .day, value: -3, to: now)!)]
        )

        let report = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertNotEqual(report.state, .stalled)
    }

    func testPhase1CC_RecommendationsIncludeEvidenceAndRequireOverloadProof() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.RecommendationsEvidence")
        let cal = Calendar.gregorian()
        let now = Date.now

        // 5 أهداف نشطة لكن الهدف يسير على المسار -> لا يُقترح تقليل الأهداف لمجرد العدد
        let activeGoals = (1...5).map { Goal(title: "هدف \($0)", createdAt: cal.date(byAdding: .day, value: -5, to: now)!) }
        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 5, unit: "وحدة"),
            history: [
                GoalHistoryEvent(title: "تقدم 1", date: cal.date(byAdding: .day, value: -3, to: now)!),
                GoalHistoryEvent(title: "تقدم 2", date: cal.date(byAdding: .day, value: -1, to: now)!)
            ]
        )

        let onTrackReport = GoalIntelligenceEngine.analyze(
            goal: activeGoals[0],
            allGoals: activeGoals,
            extended: ext,
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertFalse(onTrackReport.recommendations.contains { $0.kind == .reduceActiveGoalLoad })
        for rec in onTrackReport.recommendations {
            XCTAssertFalse(rec.evidence.isEmpty)
            XCTAssertTrue(rec.isOptionalRecommendation)
        }
    }

    func testPhase1CC_RepeatedAnalysisIsDeterministic() throws {
        let defaults = cleanDefaults("Unified.Phase1CC.Deterministic")
        let cal = Calendar.gregorian()
        let now = Date.now

        let goal = Goal(title: "هدف ثابت", targetDate: cal.date(byAdding: .day, value: 15, to: now), createdAt: cal.date(byAdding: .day, value: -5, to: now)!)
        let ext = GoalExtendedData(target: GoalMeasurableTarget(targetValue: 20, currentValue: 5, unit: "درس"))

        let r1 = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        let r2 = GoalIntelligenceEngine.analyze(goal: goal, extended: ext, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(r1, r2)
    }

    func testPhase1CC_AnalysisDoesNotMutateGoalXPOrStreak() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CC.NoSideEffects")
        let cal = Calendar.gregorian()
        let now = Date.now
        let today = DayKey(date: now, calendar: cal)

        let goal = Goal(title: "هدف محمي", createdAt: cal.date(byAdding: .day, value: -6, to: now)!)
        let habit = Habit(name: "عادة مرتبطة", createdAt: cal.date(byAdding: .day, value: -6, to: now)!)
        habit.createdDayKey = today.adding(days: -6).rawValue
        context.insert(goal)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults)
        try context.save()

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let streakBefore = habit.currentStreak(today: today)
        let statusBefore = goal.status

        _ = GoalIntelligenceEngine.analyze(
            goal: goal,
            habits: [habit],
            extended: GoalExtendedData(linkedHabitIDs: [habit.id]),
            now: now,
            calendar: cal,
            defaults: defaults
        )

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(habit.currentStreak(today: today), streakBefore)
        XCTAssertEqual(goal.status, statusBefore)
        XCTAssertFalse(goal.isCompleted)
    }

    private func contextSave(_ context: ModelContext) {
        try? context.save()
    }

    private func contextLink(goal: Goal, task: DailyTask, in context: ModelContext) {
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))
        try? context.save()
    }

    // MARK: - Phase 1C-D: Weekly Review Intelligence

    func testPhase1CD_CompletedWeekOverviewAndActiveDays() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.CompletedWeek")
        let cal = Calendar.gregorian()
        // أسبوع مكتمل من الأحد 2026-11-29 إلى السبت 2026-12-05
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let habit = Habit(name: "قراءة", createdAt: weekStart.date())
        habit.createdDayKey = weekStart.rawValue
        let task = DailyTask(title: "مهمة الأسبوع", day: weekStart.adding(days: 1).date())
        context.insert(habit)
        context.insert(task)
        habit.seedInitialSchedulePeriod(in: context)
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: weekStart, source: "test", in: context, defaults: defaults, now: weekStart.date())
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: weekStart.adding(days: 2), source: "test", in: context, defaults: defaults, now: weekStart.adding(days: 2).date())
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults, now: weekStart.adding(days: 1).date())
        task.completedAt = weekStart.adding(days: 1).date()
        _ = ActivityProgressEngine.recordFocusSession(title: "تركيز", durationMinutes: 30, now: weekStart.adding(days: 3).date(), calendar: cal, defaults: defaults)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [habit],
            tasks: [task],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertFalse(report.overview.isPartialWeek)
        XCTAssertEqual(report.overview.elapsedDays, 7)
        XCTAssertEqual(report.overview.habitCompletions, 2)
        XCTAssertEqual(report.overview.completedTasks, 1)
        XCTAssertEqual(report.overview.totalFocusMinutes, 30)
        XCTAssertEqual(report.overview.activeDaysCount, 4)
        XCTAssertTrue(report.hasSufficientData)
    }

    func testPhase1CD_EmptyWeekHandlesGracefullyWithoutFabrication() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.EmptyWeek")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-22")!
        let weekEnd = DayKey(rawValue: "2026-11-28")!

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertFalse(report.hasSufficientData)
        XCTAssertFalse(report.overview.hasSufficientData)
        XCTAssertEqual(report.overview.activeDaysCount, 0)
        XCTAssertNil(report.overview.totalFocusMinutes)
        XCTAssertNil(report.habits)
        XCTAssertNil(report.goals)
        XCTAssertNil(report.productivity)
        XCTAssertNil(report.recoveryAndBalance)
        XCTAssertFalse(report.recommendations.isEmpty)
    }

    func testPhase1CD_PartialWeekRespectsElapsedDays() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.PartialWeek")
        let cal = Calendar.gregorian() // firstWeekday = 1 (Sunday)
        // الأربعاء 2026-12-09 -> الأسبوع 2026-12-06 .. 2026-12-12، المنقضي 4 أيام
        let wednesday = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 14, minute: 0))!

        let report = WeeklyReviewEngine.analyze(
            weekContaining: wednesday,
            now: wednesday,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertTrue(report.overview.isPartialWeek)
        XCTAssertEqual(report.overview.weekStart.rawValue, "2026-12-06")
        XCTAssertEqual(report.overview.weekEnd.rawValue, "2026-12-12")
        XCTAssertEqual(report.overview.effectiveEndDay.rawValue, "2026-12-09")
        XCTAssertEqual(report.overview.elapsedDays, 4)
    }

    func testPhase1CD_RespectsCalendarFirstWeekday() throws {
        let day = DayKey(rawValue: "2026-12-10")! // الخميس (weekday == 5)

        var sundayCal = Calendar.gregorian()
        sundayCal.firstWeekday = 1 // الأحد
        let sundayRange = WeeklyReviewEngine.weekRange(containing: day, calendar: sundayCal)
        XCTAssertEqual(sundayRange.start.rawValue, "2026-12-06")
        XCTAssertEqual(sundayRange.end.rawValue, "2026-12-12")

        var saturdayCal = Calendar.gregorian()
        saturdayCal.firstWeekday = 7 // السبت
        let saturdayRange = WeeklyReviewEngine.weekRange(containing: day, calendar: saturdayCal)
        XCTAssertEqual(saturdayRange.start.rawValue, "2026-12-05")
        XCTAssertEqual(saturdayRange.end.rawValue, "2026-12-11")
    }

    func testPhase1CD_EquivalentTwoWeekComparison() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.TwoWeeks")
        let cal = Calendar.gregorian()
        let prevStart = DayKey(rawValue: "2026-11-22")!
        let curStart = DayKey(rawValue: "2026-11-29")!
        let curEnd = DayKey(rawValue: "2026-12-05")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let habit = Habit(name: "تأمل", createdAt: prevStart.date())
        habit.createdDayKey = prevStart.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        // الأسبوع السابق: 2 إنجازات، الأسبوع الحالي: 4 إنجازات
        HabitLogService.insertLog(for: habit, on: prevStart, in: context)
        HabitLogService.insertLog(for: habit, on: prevStart.adding(days: 2), in: context)
        for offset in 0..<4 {
            HabitLogService.insertLog(for: habit, on: curStart.adding(days: offset), in: context)
        }
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: curStart,
            endDay: curEnd,
            habits: [habit],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.comparison?.isComparable, true)
        XCTAssertEqual(report.comparison?.habitCompletionsDelta, 2)
        XCTAssertEqual(report.comparison?.activeDaysDelta, 2)
    }

    func testPhase1CD_UnequalPeriodComparisonGuard() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.UnequalGuard")
        let cal = Calendar.gregorian()
        // الإثنين (اليوم الثاني فقط من الأسبوع الجزئي)
        let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 10, minute: 0))!

        let partialEarly = WeeklyReviewEngine.analyze(
            weekContaining: monday,
            now: monday,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(partialEarly.comparison?.isComparable, false)
        XCTAssertNotNil(partialEarly.comparison?.incomparabilityReason)

        // مقارنة مباشرة بفترات مختلفة الطول (3 أيام مقابل 7 أيام)
        let explicitMismatch = WeeklyReviewEngine.compare(
            currentStart: DayKey(rawValue: "2026-12-06")!,
            currentEnd: DayKey(rawValue: "2026-12-08")!,
            previousStart: DayKey(rawValue: "2026-11-29")!,
            previousEnd: DayKey(rawValue: "2026-12-05")!,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertFalse(explicitMismatch.isComparable)
    }

    func testPhase1CD_HabitReviewRespectsRestDaysAndPause() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.HabitRestPause")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!

        // عادة يومي الأحد (1) والثلاثاء (3) فقط -> تم إنجازهما بالكامل (100%)
        let weekdayHabit = Habit(name: "جري", targetWeekdays: [1, 3], createdAt: weekStart.adding(days: -7).date())
        weekdayHabit.createdDayKey = weekStart.adding(days: -7).rawValue
        context.insert(weekdayHabit)
        weekdayHabit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: weekdayHabit, on: weekStart, in: context) // الأحد
        HabitLogService.insertLog(for: weekdayHabit, on: weekStart.adding(days: 2), in: context) // الثلاثاء

        // عادة متوقفة طوال الأسبوع
        let pausedHabit = Habit(name: "عادة متوقفة", createdAt: weekStart.adding(days: -7).date())
        pausedHabit.createdDayKey = weekStart.adding(days: -7).rawValue
        context.insert(pausedHabit)
        pausedHabit.seedInitialSchedulePeriod(in: context)
        pausedHabit.pause(from: weekStart, in: context)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [weekdayHabit, pausedHabit],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.habits?.consistentHabits.map(\.id), [weekdayHabit.id])
        XCTAssertTrue(report.habits?.decliningHabits.isEmpty == true)
    }

    func testPhase1CD_HabitReviewSupportsFlexibleWeekly() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.FlexWeekly")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!

        let flexHabit = Habit(name: "مراجعة", createdAt: weekStart.adding(days: -7).date())
        flexHabit.createdDayKey = weekStart.adding(days: -7).rawValue
        context.insert(flexHabit)
        flexHabit.seedInitialSchedulePeriod(in: context)
        HabitSmartPersistence.updateProfile(for: flexHabit.id, defaults: defaults) { p in
            p.scheduleCadence = .flexibleWeekly
            p.weeklyTargetCount = 3
        }
        HabitLogService.insertLog(for: flexHabit, on: weekStart, in: context)
        HabitLogService.insertLog(for: flexHabit, on: weekStart.adding(days: 2), in: context)
        HabitLogService.insertLog(for: flexHabit, on: weekStart.adding(days: 5), in: context)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [flexHabit],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.habits?.consistentHabits.first?.isFlexibleWeekly, true)
        XCTAssertEqual(report.habits?.consistentHabits.first?.adherenceRate ?? -1, 1.0, accuracy: 0.001)
    }

    func testPhase1CD_HabitReviewDetectsRecoveredHabit() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.RecoveredHabit")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!

        let habit = Habit(name: "مشي", createdAt: weekStart.adding(days: -14).date())
        habit.createdDayKey = weekStart.adding(days: -14).rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        // التزام سابق ثم انقطاع (-7..-4) ثم عودة في نهاية الأسبوع (-2..0)
        for offset in 8...12 {
            HabitLogService.insertLog(for: habit, on: weekEnd.adding(days: -offset), in: context)
        }
        HabitLogService.insertLog(for: habit, on: weekEnd.adding(days: -2), in: context)
        HabitLogService.insertLog(for: habit, on: weekEnd.adding(days: -1), in: context)
        HabitLogService.insertLog(for: habit, on: weekEnd, in: context)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [habit],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.habits?.recoveredHabits.map(\.id), [habit.id])
        XCTAssertGreaterThanOrEqual(report.recoveryAndBalance?.returnEpisodesCount ?? 0, 1)
    }

    func testPhase1CD_GoalReviewIdentifiesProgressingGoal() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.ProgressingGoal")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let weekEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let goal = Goal(
            title: "إنهاء 10 وحدات",
            targetDate: cal.date(byAdding: .day, value: 10, to: now),
            createdAt: cal.date(byAdding: .day, value: -9, to: now)!
        )
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 10, currentValue: 5, unit: "وحدة")
            ext.history = [
                GoalHistoryEvent(title: "تقدم", date: cal.date(byAdding: .day, value: -2, to: now)!)
            ]
        }

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            goals: [goal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.goals?.progressingGoals.map(\.id), [goal.id])
    }

    func testPhase1CD_GoalReviewIdentifiesStalledOrOverdueGoal() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.StalledGoal")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let weekEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let overdueGoal = Goal(
            title: "هدف متأخر",
            targetDate: cal.date(byAdding: .day, value: -2, to: now),
            createdAt: cal.date(byAdding: .day, value: -15, to: now)!
        )
        GoalRoutinePersistence.updateExtendedData(for: overdueGoal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 10, currentValue: 3, unit: "فصل")
        }

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            goals: [overdueGoal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.goals?.stalledOrOverdueGoals.map(\.id), [overdueGoal.id])
    }

    func testPhase1CD_CompletedTasksDoNotCountAsDirectGoalCompletion() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.TaskGoalSeparation")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let weekEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let goal = Goal(title: "هدف بقياس رقمي", createdAt: cal.date(byAdding: .day, value: -5, to: now)!)
        let task = DailyTask(title: "مهمة مساندة", day: now)
        context.insert(goal)
        context.insert(task)
        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)
        context.insert(link)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 100, currentValue: 0, unit: "صفحة")
        }
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults, now: now)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            tasks: [task],
            goals: [goal],
            links: [link],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.overview.completedTasks, 1)
        XCTAssertEqual(report.overview.completedGoals, 0)
        XCTAssertFalse(goal.isCompleted)
    }

    func testPhase1CD_DeduplicatesActivityEventsByEventKey() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.DedupEvents")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!

        let e1 = ActivityEvent(eventKey: "task:same", domain: .task, title: "مهمة", dayKey: weekStart.rawValue, timestamp: weekStart.date())
        let e2 = ActivityEvent(eventKey: "task:same", domain: .task, title: "مهمة", dayKey: weekStart.rawValue, timestamp: weekStart.date())
        ActivityLedgerPersistence.saveEvents([e1, e2], defaults: defaults)

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.overview.totalUniqueEvents, 1)
    }

    func testPhase1CD_ProductivityDailyDistributionAndRepeatedActivities() throws {
        let defaults = cleanDefaults("Unified.Phase1CD.Productivity")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!

        let e1 = ActivityEvent(eventKey: "habit:1:1", domain: .habit, title: "قراءة", dayKey: weekStart.rawValue, timestamp: weekStart.date())
        let e2 = ActivityEvent(eventKey: "habit:1:2", domain: .habit, title: "قراءة", dayKey: weekStart.adding(days: 1).rawValue, timestamp: weekStart.adding(days: 1).date())
        let e3 = ActivityEvent(eventKey: "habit:1:3", domain: .habit, title: "قراءة", dayKey: weekStart.adding(days: 2).rawValue, timestamp: weekStart.adding(days: 2).date())
        ActivityLedgerPersistence.saveEvents([e1, e2, e3], defaults: defaults)

        _ = WellbeingIntelligenceEngine.recordFocusSession(title: "برمجة", durationMinutes: 45, now: weekStart.date(), calendar: cal, defaults: defaults)

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.productivity?.dailyDistribution.count, 7)
        XCTAssertEqual(report.productivity?.focusSessionsCount, 1)
        XCTAssertEqual(report.productivity?.totalFocusMinutes, 45)
        XCTAssertEqual(report.productivity?.topRepeatedActivities.first?.title, "قراءة")
        XCTAssertEqual(report.productivity?.topRepeatedActivities.first?.count, 3)
    }

    func testPhase1CD_RecoveryAndBalanceIncludesSleepWhenAvailable() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.SleepBalance")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!

        let d1 = weekStart
        let d2 = weekStart.adding(days: 1)
        let log1 = SleepLog(
            dayKey: d1.rawValue,
            bedtime: SleepCalculationService.wallClockDate(on: d1.adding(days: -1), minutes: 23 * 60, calendar: cal),
            wakeTime: SleepCalculationService.wallClockDate(on: d1, minutes: 6 * 60 + 30, calendar: cal),
            durationMinutes: 450
        )
        let log2 = SleepLog(
            dayKey: d2.rawValue,
            bedtime: SleepCalculationService.wallClockDate(on: d2.adding(days: -1), minutes: 23 * 60 + 10, calendar: cal),
            wakeTime: SleepCalculationService.wallClockDate(on: d2, minutes: 6 * 60 + 40, calendar: cal),
            durationMinutes: 450
        )
        context.insert(log1)
        context.insert(log2)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            sleepLogs: [log1, log2],
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.recoveryAndBalance?.sleepNightsLogged, 2)
        XCTAssertEqual(report.recoveryAndBalance?.averageSleepMinutes, 450)
        XCTAssertNotNil(report.recoveryAndBalance?.sleepRegularityPercent)
    }

    func testPhase1CD_RecommendationsHaveEvidenceAndMaxThreeCap() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.RecommendationsCap")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let weekEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        // توليد عدة إشارات: هدف متأخر + عادات متراجعة + مهام متأخرة + نوم متذبذب
        let goal = Goal(title: "هدف متأخر", targetDate: cal.date(byAdding: .day, value: -1, to: now), createdAt: cal.date(byAdding: .day, value: -15, to: now)!)
        let habit = Habit(name: "عادة متراجعة", createdAt: cal.date(byAdding: .day, value: -15, to: now)!)
        habit.createdDayKey = weekStart.adding(days: -10).rawValue
        let t1 = DailyTask(title: "متأخرة 1", day: cal.date(byAdding: .day, value: -3, to: now)!)
        let t2 = DailyTask(title: "متأخرة 2", day: cal.date(byAdding: .day, value: -2, to: now)!)
        context.insert(goal)
        context.insert(habit)
        context.insert(t1)
        context.insert(t2)
        habit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: habit, on: weekStart, in: context)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [habit],
            tasks: [t1, t2],
            goals: [goal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertLessThanOrEqual(report.recommendations.count, 3)
        XCTAssertEqual(report.recommendations.filter { $0.priority == .primary }.count, 1)
        for rec in report.recommendations {
            XCTAssertFalse(rec.evidence.isEmpty)
            XCTAssertTrue(rec.isOptionalRecommendation)
        }
    }

    func testPhase1CD_InsufficientDataSuppressesMisleadingComparison() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.NoPrevComparison")
        let cal = Calendar.gregorian()
        let curStart = DayKey(rawValue: "2026-12-06")!
        let curEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        // نشاط في الأسبوع الحالي فقط دون أي بيانات في الأسبوع السابق
        let task = DailyTask(title: "مهمة جديدة", day: now)
        context.insert(task)
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults, now: now)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: curStart,
            endDay: curEnd,
            tasks: [task],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.comparison?.isComparable, false)
        XCTAssertNil(report.comparison?.completedTasksDelta)
    }

    func testPhase1CD_RepeatedAnalysisIsDeterministicAndMutatesNoXPOrStreak() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1CD.Deterministic")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let weekEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let habit = Habit(name: "مشي", createdAt: weekStart.date())
        habit.createdDayKey = weekStart.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: weekStart, source: "test", in: context, defaults: defaults, now: weekStart.date())
        try context.save()

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let streakBefore = habit.currentStreak(today: DayKey(date: now, calendar: cal))

        let r1 = WeeklyReviewEngine.analyze(startDay: weekStart, endDay: weekEnd, habits: [habit], now: now, calendar: cal, defaults: defaults)
        let r2 = WeeklyReviewEngine.analyze(startDay: weekStart, endDay: weekEnd, habits: [habit], now: now, calendar: cal, defaults: defaults)

        XCTAssertEqual(r1, r2)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(habit.currentStreak(today: DayKey(date: now, calendar: cal)), streakBefore)
    }

    // MARK: - Phase 1D: Daily Planner Engine

    func testPhase1D_01_EmptyDay() throws {
        let defaults = cleanDefaults("Unified.Phase1D.01.EmptyDay")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let report = DailyPlannerEngine.analyzeDay(for: today, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.plan.planningStatus, .empty)
        XCTAssertTrue(report.plan.plannedItems.isEmpty)
        XCTAssertTrue(report.plan.timeBlocks.isEmpty)
        XCTAssertTrue(report.plan.unscheduledItems.isEmpty)
        XCTAssertEqual(report.plan.workload.level, .insufficientData)
        XCTAssertFalse(report.hasSufficientData)
    }

    func testPhase1D_02_DayWithTasks() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.02.Tasks")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let scheduledTask = DailyTask(title: "مهمة مجدولة", day: now)
        let unscheduledTask = DailyTask(title: "مهمة مرنة", day: now)
        context.insert(scheduledTask)
        context.insert(unscheduledTask)
        try context.save()

        TaskPlanMetaStore.save(
            TaskPlanMetaStore.Meta(reminderMinutes: 10 * 60, estimatedMinutes: 45),
            for: scheduledTask.id,
            defaults: defaults
        )

        let plan = DailyPlannerEngine.buildPlan(
            for: today,
            tasks: [scheduledTask, unscheduledTask],
            taskPriorities: [scheduledTask.id: .high, unscheduledTask.id: .low],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(plan.plannedItems.count, 2)
        XCTAssertEqual(plan.timeBlocks.count, 1)
        XCTAssertEqual(plan.timeBlocks.first?.itemID, scheduledTask.id)
        XCTAssertEqual(plan.unscheduledItems.count, 1)
        XCTAssertEqual(plan.unscheduledItems.first?.itemID, unscheduledTask.id)
    }

    func testPhase1D_03_ScheduledHabits() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.03.ScheduledHabits")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")! // الخميس (weekday == 5)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let habit = Habit(name: "قراءة صباحية", targetWeekdays: [1, 3, 5], createdAt: today.adding(days: -7).date(), reminderMinutes: 7 * 60)
        habit.createdDayKey = today.adding(days: -7).rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, habits: [habit], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(plan.plannedItems.count, 1)
        XCTAssertEqual(plan.plannedItems.first?.sourceType, .habit)
        XCTAssertEqual(plan.timeBlocks.first?.startMinute, 7 * 60)
    }

    func testPhase1D_04_RestDaysExcluded() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.04.RestDays")
        let cal = Calendar.gregorian()
        let thursday = DayKey(rawValue: "2026-12-10")! // الخميس (weekday == 5)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        // عادة مجدولة أيام الأحد والثلاثاء والسبت (1, 3, 7) -> الخميس يوم راحة
        let habit = Habit(name: "جري", targetWeekdays: [1, 3, 7], createdAt: thursday.adding(days: -7).date())
        habit.createdDayKey = thursday.adding(days: -7).rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: thursday, habits: [habit], now: now, calendar: cal, defaults: defaults)
        XCTAssertTrue(plan.plannedItems.isEmpty)
    }

    func testPhase1D_05_FlexibleWeeklyHabits() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.05.FlexibleWeekly")
        let cal = Calendar.gregorian()
        let thursday = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let flexHabit = Habit(name: "مراجعة أسبوعية", createdAt: thursday.adding(days: -14).date())
        flexHabit.createdDayKey = thursday.adding(days: -14).rawValue
        context.insert(flexHabit)
        flexHabit.seedInitialSchedulePeriod(in: context)
        HabitSmartPersistence.updateProfile(for: flexHabit.id, defaults: defaults) { p in
            p.scheduleCadence = .flexibleWeekly
            p.weeklyTargetCount = 2
        }
        // استُوفي هدف الأسبوع مسبقاً (يومان في هذا الأسبوع) -> لا تُدرج في خطة اليوم كمتطلب إضافي
        HabitLogService.insertLog(for: flexHabit, on: thursday.adding(days: -3), in: context)
        HabitLogService.insertLog(for: flexHabit, on: thursday.adding(days: -1), in: context)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: thursday, habits: [flexHabit], now: now, calendar: cal, defaults: defaults)
        XCTAssertTrue(plan.plannedItems.isEmpty)
    }

    func testPhase1D_06_PausedHabitsExcluded() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.06.Paused")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let pausedHabit = Habit(name: "عادة متوقفة", createdAt: today.adding(days: -10).date())
        pausedHabit.createdDayKey = today.adding(days: -10).rawValue
        context.insert(pausedHabit)
        pausedHabit.seedInitialSchedulePeriod(in: context)
        pausedHabit.pause(from: today.adding(days: -2), in: context)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, habits: [pausedHabit], now: now, calendar: cal, defaults: defaults)
        XCTAssertTrue(plan.plannedItems.isEmpty)
    }

    func testPhase1D_07_HabitInRecoveryUsesMinimumAndSuggests() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.07.Recovery")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let habit = Habit(
            name: "تمارين كاملة 45 دقيقة",
            createdAt: today.adding(days: -12).date(),
            minimumVersion: "إحماء 5 دقائق فقط"
        )
        habit.createdDayKey = today.adding(days: -12).rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        for offset in 5...10 {
            HabitLogService.insertLog(for: habit, on: today.adding(days: -offset), in: context)
        }
        try context.save()

        let report = DailyPlannerEngine.analyzeDay(for: today, habits: [habit], now: now, calendar: cal, defaults: defaults)
        let planned = report.plan.plannedItems.first
        XCTAssertEqual(planned?.isRecoverySuggested, true)
        XCTAssertEqual(planned?.title, "إحماء 5 دقائق فقط")
        XCTAssertTrue(report.unfinished.recoveryHabitIDs.contains(habit.id))
    }

    func testPhase1D_08_BusyDayUsesMinimumVersion() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.08.BusyDay")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!
        defaults.set(today.rawValue, forKey: AppSettingsKeys.busyDayKey)

        let habit = Habit(
            name: "قراءة 30 صفحة",
            createdAt: today.adding(days: -5).date(),
            minimumVersion: "قراءة صفحتين"
        )
        habit.createdDayKey = today.adding(days: -5).rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: habit, on: today.adding(days: -1), in: context)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, habits: [habit], now: now, calendar: cal, defaults: defaults)
        XCTAssertTrue(plan.isBusyDay)
        XCTAssertEqual(plan.plannedItems.first?.title, "قراءة صفحتين")
    }

    func testPhase1D_09_GoalLinkedTaskIncreasesRelevanceAndHighlightsGoal() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.09.GoalLinkedTask")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let goal = Goal(title: "إطلاق التطبيق", targetDate: cal.date(byAdding: .day, value: -1, to: now), createdAt: cal.date(byAdding: .day, value: -10, to: now)!)
        let linkedTask = DailyTask(title: "إنهاء الشاشة الرئيسية", day: now)
        let plainTask = DailyTask(title: "مهمة عامة", day: now)
        context.insert(goal)
        context.insert(linkedTask)
        context.insert(plainTask)
        let link = GoalTaskLink(goalID: goal.id, taskID: linkedTask.id)
        context.insert(link)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(
            for: today,
            tasks: [plainTask, linkedTask],
            goals: [goal],
            links: [link],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(plan.highlightedGoalIDs, [goal.id])
        XCTAssertEqual(plan.plannedItems.first?.itemID, linkedTask.id)
        XCTAssertEqual(plan.plannedItems.first?.goalIDs, [goal.id])
    }

    func testPhase1D_10_IndependentTaskWorksWithoutGoal() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.10.IndependentTask")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let task = DailyTask(title: "مهمة مستقلة", day: now)
        context.insert(task)
        try context.save()

        let report = DailyPlannerEngine.analyzeDay(for: today, tasks: [task], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.plan.plannedItems.count, 1)
        XCTAssertTrue(report.plan.plannedItems.first?.goalIDs.isEmpty == true)
        XCTAssertEqual(report.nextBestAction.itemID, task.id)
    }

    func testPhase1D_11_GoalWithoutTasksOrHabitsHandledCleanly() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.11.GoalNoLinks")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let goal = Goal(title: "هدف بدون أنشطة", createdAt: cal.date(byAdding: .day, value: -5, to: now)!)
        context.insert(goal)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, goals: [goal], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(plan.highlightedGoalIDs, [goal.id])
        XCTAssertTrue(plan.plannedItems.isEmpty)
    }

    func testPhase1D_12_TaskCompletionDoesNotCompleteGoal() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.12.TaskNotGoal")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let goal = Goal(title: "هدف كبير", createdAt: cal.date(byAdding: .day, value: -5, to: now)!)
        let task = DailyTask(title: "مهمة مساندة", day: now)
        context.insert(goal)
        context.insert(task)
        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)
        context.insert(link)
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults, now: now)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: [task], goals: [goal], links: [link], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(plan.completionSummary.completedCount, 1)
        XCTAssertFalse(goal.isCompleted)
    }

    func testPhase1D_13_MultiStepRoutineIncludedAndTracksRemaining() throws {
        let defaults = cleanDefaults("Unified.Phase1D.13.MultiStepRoutine")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let s1 = RoutineStep(title: "خطوة 1", durationMinutes: 10)
        let s2 = RoutineStep(title: "خطوة 2", durationMinutes: 15)
        let routine = Routine(title: "روتين الصباح", kind: .morning, steps: [s1, s2])

        let report = DailyPlannerEngine.analyzeDay(
            for: today,
            routines: [routine],
            routineLogs: [:],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.plan.plannedItems.first?.sourceType, .routine)
        XCTAssertEqual(report.plan.plannedItems.first?.estimatedDurationMinutes, 25)
        XCTAssertEqual(report.unfinished.incompleteRoutineIDs, [routine.id])
    }

    func testPhase1D_14_RoutineLinkedToHabitDoesNotDuplicateEvents() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.14.RoutineHabitNoDup")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let habit = Habit(name: "شرب الماء", createdAt: today.date())
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let step = RoutineStep(title: "كوب ماء", durationMinutes: 5, linkedHabitID: habit.id)
        let routine = Routine(title: "روتين الصباح", kind: .morning, steps: [step])

        _ = DailyPlannerEngine.buildPlan(for: today, habits: [habit], routines: [routine], now: now, calendar: cal, defaults: defaults)
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).isEmpty)
    }

    func testPhase1D_15_ConflictDetectionForOverlappingBlocks() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.15.Conflicts")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 0))!

        let t1 = DailyTask(title: "اجتماع أ", day: now)
        let t2 = DailyTask(title: "اجتماع ب", day: now)
        context.insert(t1)
        context.insert(t2)
        try context.save()

        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: 10 * 60, estimatedMinutes: 60), for: t1.id, defaults: defaults)
        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: 10 * 60 + 30, estimatedMinutes: 45), for: t2.id, defaults: defaults)

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: [t1, t2], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(plan.conflicts.count, 1)
        XCTAssertEqual(plan.conflicts.first?.overlapMinutes, 30)
        XCTAssertEqual(plan.planningStatus, .overloaded)
    }

    func testPhase1D_16_RescheduleItemFindsNonConflictingSlot() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.16.RescheduleSlot")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let busyTask = DailyTask(title: "كتلة صباحية", day: now)
        let flexibleTask = DailyTask(title: "مهمة تحتاج وقتاً", day: now)
        context.insert(busyTask)
        context.insert(flexibleTask)
        try context.save()

        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: 9 * 60, estimatedMinutes: 60), for: busyTask.id, defaults: defaults)
        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: nil, estimatedMinutes: 45), for: flexibleTask.id, defaults: defaults)

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: [busyTask, flexibleTask], now: now, calendar: cal, defaults: defaults)
        let unscheduled = try XCTUnwrap(plan.unscheduledItems.first(where: { $0.itemID == flexibleTask.id }))
        let suggestion = DailyPlannerEngine.rescheduleItem(unscheduled, in: plan)
        XCTAssertFalse(suggestion.isDeferredToFutureDay)
        XCTAssertEqual(suggestion.suggestedDay, today)
        XCTAssertEqual(suggestion.suggestedStartMinute, 10 * 60)
        XCTAssertTrue(suggestion.isOptionalRecommendation)
    }

    func testPhase1D_17_BufferTimeReservedInAvailableCapacity() throws {
        let defaults = cleanDefaults("Unified.Phase1D.17.Buffer")
        let today = DayKey(rawValue: "2026-12-10")!
        let prefs = PlanningPreferences(dayStartMinute: 8 * 60, dayEndMinute: 18 * 60, bufferRatio: 0.20)

        let available = DailyPlannerEngine.calculateAvailableTime(
            for: today,
            timeBlocks: [],
            preferences: prefs,
            currentMinuteOfDay: 8 * 60,
            defaults: defaults
        )
        XCTAssertEqual(available.rawAvailableMinutes, 600)
        XCTAssertEqual(available.reservedBufferMinutes, 120)
        XCTAssertEqual(available.usableCapacityMinutes, 480)
    }

    func testPhase1D_18_OverloadedDayTriggersAssessmentAndRecommendations() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.18.Overloaded")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 16, minute: 0))!

        // من 16:00 إلى 22:00 = 360 دقيقة، بينما لدينا 400 دقيقة مهام
        var tasks: [DailyTask] = []
        for idx in 1...4 {
            let t = DailyTask(title: "مهمة ثقيلة \(idx)", day: now)
            context.insert(t)
            TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: nil, estimatedMinutes: 100), for: t.id, defaults: defaults)
            tasks.append(t)
        }
        try context.save()

        let report = DailyPlannerEngine.analyzeDay(for: today, tasks: tasks, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.plan.workload.level, .overloaded)
        XCTAssertEqual(report.plan.planningStatus, .overloaded)
        XCTAssertFalse(report.recommendations.isEmpty)
        XCTAssertLessThanOrEqual(report.recommendations.count, DailyPlannerEngine.maxRecommendations)
    }

    func testPhase1D_19_NextBestActionHasReasonAndEvidence() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.19.NextBestAction")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let overdue = DailyTask(title: "تسليم التقرير", day: cal.date(byAdding: .day, value: -1, to: now)!)
        context.insert(overdue)
        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: nil, estimatedMinutes: 30), for: overdue.id, defaults: defaults)
        try context.save()

        let report = DailyPlannerEngine.analyzeDay(
            for: today,
            tasks: [overdue],
            taskPriorities: [overdue.id: .high],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(report.nextBestAction.itemID, overdue.id)
        XCTAssertFalse(report.nextBestAction.reason.isEmpty)
        XCTAssertFalse(report.nextBestAction.supportingEvidence.isEmpty)
    }

    func testPhase1D_20_ReplanAfterEarlyTaskFinish() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.20.ReplanEarly")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let doneTask = DailyTask(title: "مهمة منتهية مبكراً", day: now)
        doneTask.isDone = true
        let nextTask = DailyTask(title: "مهمة تالية", day: now)
        context.insert(doneTask)
        context.insert(nextTask)
        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: nil, estimatedMinutes: 30), for: nextTask.id, defaults: defaults)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: [doneTask, nextTask], now: now, calendar: cal, defaults: defaults)
        let proposal = DailyPlannerEngine.rebalanceDay(
            plan: plan,
            trigger: .taskFinishedEarly,
            fromMinute: 9 * 60 + 20,
            defaults: defaults
        )
        XCTAssertEqual(proposal.keepTodayItems.map(\.itemID), [nextTask.id])
        XCTAssertTrue(proposal.rescheduleSuggestions.isEmpty)
        XCTAssertFalse(proposal.isAutomaticMutation)
    }

    func testPhase1D_21_ReplanAfterDelayedActivityDefersOverflow() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.21.ReplanDelayed")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 20, minute: 0))!

        var tasks: [DailyTask] = []
        for idx in 1...3 {
            let t = DailyTask(title: "مهمة متبقية \(idx)", day: now)
            context.insert(t)
            TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: nil, estimatedMinutes: 60), for: t.id, defaults: defaults)
            tasks.append(t)
        }
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: tasks, now: now, calendar: cal, defaults: defaults)
        let proposal = DailyPlannerEngine.rebalanceDay(
            plan: plan,
            trigger: .activityDelayed,
            fromMinute: 20 * 60,
            defaults: defaults
        )
        XCTAssertFalse(proposal.rescheduleSuggestions.isEmpty)
        XCTAssertTrue(proposal.rescheduleSuggestions.allSatisfy { $0.isDeferredToFutureDay })
    }

    func testPhase1D_22_ReplanDoesNotDumpAllItemsIntoEvening() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.22.NoEveningDump")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 20, minute: 30))!

        var tasks: [DailyTask] = []
        for idx in 1...4 {
            let t = DailyTask(title: "مهمة \(idx)", day: now)
            context.insert(t)
            TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: nil, estimatedMinutes: 45), for: t.id, defaults: defaults)
            tasks.append(t)
        }
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: tasks, now: now, calendar: cal, defaults: defaults)
        let proposal = DailyPlannerEngine.rebalanceDay(
            plan: plan,
            trigger: .activityMissed,
            fromMinute: 20 * 60 + 30,
            defaults: defaults
        )
        // من 20:30 إلى 22:00 = 90 دقيقة فقط (وبعد الاحتياطي ~72 دقيقة) -> يُبقي عنصراً واحداً ويرحّل البقية
        XCTAssertLessThanOrEqual(proposal.keepTodayItems.count, 1)
        XCTAssertGreaterThanOrEqual(proposal.rescheduleSuggestions.count, 3)
    }

    func testPhase1D_23_SleepAndQuietHoursProtected() throws {
        let defaults = cleanDefaults("Unified.Phase1D.23.QuietAndSleep")
        defaults.set(true, forKey: AppSettingsKeys.quietHoursEnabled)
        defaults.set(21 * 60, forKey: AppSettingsKeys.quietStartMinutes)
        defaults.set(6 * 60, forKey: AppSettingsKeys.quietEndMinutes)

        let today = DayKey(rawValue: "2026-12-10")!
        let available = DailyPlannerEngine.calculateAvailableTime(
            for: today,
            timeBlocks: [],
            preferences: PlanningPreferences(dayStartMinute: 6 * 60, dayEndMinute: 23 * 60),
            currentMinuteOfDay: 6 * 60,
            defaults: defaults
        )
        XCTAssertEqual(available.dayEndMinute, 21 * 60)
        XCTAssertEqual(available.sleepAndQuietMinutes, 9 * 60)
    }

    func testPhase1D_24_UnknownDurationItemDoesNotFabricateMinutes() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.24.UnknownDuration")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let task = DailyTask(title: "مهمة غير مقدرة المدة", day: now)
        context.insert(task)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: [task], now: now, calendar: cal, defaults: defaults)
        XCTAssertNil(plan.plannedItems.first?.estimatedDurationMinutes)
        XCTAssertEqual(plan.plannedItems.first?.isDurationEstimated, false)
        XCTAssertEqual(plan.workload.unknownDurationItemCount, 1)
        XCTAssertEqual(plan.workload.level, .insufficientData)
    }

    func testPhase1D_25_PlanningDoesNotCreateDuplicateActivityEvents() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.25.NoDuplicateEvents")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let task = DailyTask(title: "مهمة", day: now)
        context.insert(task)
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults, now: now)
        try context.save()

        let eventsBefore = ActivityLedgerPersistence.loadEvents(defaults: defaults).count
        _ = DailyPlannerEngine.analyzeDay(for: today, tasks: [task], now: now, calendar: cal, defaults: defaults)
        _ = DailyPlannerEngine.analyzeDay(for: today, tasks: [task], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(ActivityLedgerPersistence.loadEvents(defaults: defaults).count, eventsBefore)
    }

    func testPhase1D_26_PlanningDoesNotMutateXPOrStreak() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.26.NoXPOrStreak")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let habit = Habit(name: "قراءة", createdAt: today.adding(days: -5).date())
        habit.createdDayKey = today.adding(days: -5).rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults, now: now)
        try context.save()

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let streakBefore = habit.currentStreak(today: today)

        _ = DailyPlannerEngine.analyzeDay(for: today, habits: [habit], now: now, calendar: cal, defaults: defaults)

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(habit.currentStreak(today: today), streakBefore)
    }

    func testPhase1D_27_RepeatedPlanningIsDeterministic() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.27.Deterministic")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let task = DailyTask(title: "مهمة ثابتة", day: now)
        context.insert(task)
        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(reminderMinutes: 11 * 60, estimatedMinutes: 45), for: task.id, defaults: defaults)
        try context.save()

        let r1 = DailyPlannerEngine.analyzeDay(for: today, tasks: [task], now: now, calendar: cal, defaults: defaults)
        let r2 = DailyPlannerEngine.analyzeDay(for: today, tasks: [task], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(r1, r2)
    }

    func testPhase1D_28_UnlinkingGoalPreservesActivityInPlan() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.28.UnlinkPreserves")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let goal = Goal(title: "هدف")
        let task = DailyTask(title: "مهمة باقية", day: now)
        context.insert(goal)
        context.insert(task)
        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)
        context.insert(link)
        try context.save()

        _ = DomainRelationshipService.unlinkTask(task.id, fromGoalID: goal.id, in: context, links: [link])
        try context.save()
        let remainingLinks = try context.fetch(FetchDescriptor<GoalTaskLink>())

        let plan = DailyPlannerEngine.buildPlan(for: today, tasks: [task], goals: [goal], links: remainingLinks, now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(plan.plannedItems.count, 1)
        XCTAssertTrue(plan.plannedItems.first?.goalIDs.isEmpty == true)
    }

    func testPhase1D_29_MissingOrIncompleteDataHandledGracefully() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.29.IncompleteData")
        let cal = Calendar.gregorian()
        let today = DayKey(rawValue: "2026-12-10")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!

        let task = DailyTask(title: "مهمة بدون مدة أو وقت", day: now)
        let habit = Habit(name: "عادة بدون تذكير", createdAt: today.date())
        habit.createdDayKey = today.rawValue
        context.insert(task)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let report = DailyPlannerEngine.analyzeDay(for: today, tasks: [task], habits: [habit], now: now, calendar: cal, defaults: defaults)
        XCTAssertEqual(report.plan.plannedItems.count, 2)
        XCTAssertTrue(report.plan.conflicts.isEmpty)
        XCTAssertTrue(report.hasSufficientData)
    }

    func testPhase1D_30_DayKeyAndCalendarTimezoneHandling() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase1D.30.Timezone")
        var riyadhCal = Calendar(identifier: .gregorian)
        riyadhCal.timeZone = TimeZone(secondsFromGMT: 3 * 3600)!

        let comps = DateComponents(year: 2026, month: 12, day: 10, hour: 1, minute: 30)
        let riyadhInstant = riyadhCal.date(from: comps)!
        let riyadhDay = DayKey(date: riyadhInstant, calendar: riyadhCal)

        let task = DailyTask(title: "مهمة صباحية بتوقيت الرياض", day: riyadhInstant)
        context.insert(task)
        try context.save()

        let plan = DailyPlannerEngine.buildPlan(
            for: riyadhDay,
            tasks: [task],
            now: riyadhInstant,
            calendar: riyadhCal,
            defaults: defaults
        )
        XCTAssertEqual(plan.dayKey.rawValue, "2026-12-10")
        XCTAssertEqual(plan.plannedItems.count, 1)
    }

    // MARK: - المرحلة 2E: اختبارات البنية والتخزين والنسخ الاحتياطي والأداء (Phase 2)

    func testPhase2_DataIntegrityRepairsDuplicatesAndOrphansSafely() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase2.Integrity")
        let today = DayKey(rawValue: "2026-12-10")!

        // 1. عادة صالحة مع سجل مكرر في نفس اليوم + HabitConfig يتيم + HabitConfig بقيمة غير صالحة
        let habit = Habit(name: "قراءة يومية", targetWeekdays: [1, 2, 3, 4, 5, 6, 7], createdAt: today.date())
        context.insert(habit)
        let log1 = HabitLog(dayKey: today)
        let log2 = HabitLog(dayKey: today)
        context.insert(log1)
        context.insert(log2)
        log1.habit = habit
        log2.habit = habit

        let validCfg = HabitConfig(habitID: habit.id, kindRaw: HabitConfig.kindCounted, targetCount: 1, unit: "صفحة")
        validCfg.targetCount = 0
        context.insert(validCfg)

        let orphanCfg = HabitConfig(habitID: UUID(), kindRaw: HabitConfig.kindDone, targetCount: 1, unit: "")
        context.insert(orphanCfg)

        // 2. مهمة مكتملة بدون completedAt + TaskMeta يتيم + TaskIntelligencePersistence يتيم
        let task = DailyTask(title: "مهمة مكتملة", day: today.date())
        task.isDone = true
        task.completedAt = nil
        context.insert(task)
        context.insert(TaskMeta(taskID: UUID(), priorityRaw: 2))
        TaskIntelligencePersistence.save(TaskIntelligenceMeta(subtasks: [TaskSubtask(title: "فرعية")]), for: UUID(), defaults: defaults)

        // 3. سجلان للنوم في نفس اليوم
        let wake = today.date().addingTimeInterval(7 * 3600)
        let bed = wake.addingTimeInterval(-7 * 3600)
        let sleep1 = SleepLog(dayKey: today.rawValue, bedtime: bed, wakeTime: wake, durationMinutes: 420, updatedAt: wake)
        let sleep2 = SleepLog(dayKey: today.rawValue, bedtime: bed, wakeTime: wake, durationMinutes: 400, updatedAt: wake.addingTimeInterval(-60))
        context.insert(sleep1)
        context.insert(sleep2)

        // 4. معاملة مالية صالحة بمرجع تصنيف مكسور (يجب عدم حذف المعاملة!)
        let tx = FinanceTransaction(type: .expense, amount: 50, date: today.date(), title: "قهوة", categoryID: UUID())
        context.insert(tx)

        // 5. تكرار في ActivityLedgerPersistence
        let ev = ActivityEvent(eventKey: "dup:1", domain: .task, title: "نشاط", dayKey: today.rawValue)
        ActivityLedgerPersistence.saveEvents([ev, ev], defaults: defaults)
        try context.save()

        let report = DataIntegrityService.auditAndRepair(in: context, defaults: defaults, now: today.date())

        XCTAssertGreaterThanOrEqual(report.duplicateHabitLogsRemoved, 1)
        XCTAssertEqual(report.duplicateSleepLogsRemoved, 1)
        XCTAssertEqual(report.duplicateLedgerItemsRemoved, 1)
        XCTAssertGreaterThanOrEqual(report.orphanConfigsAndMetasRemoved, 2)
        XCTAssertEqual(report.brokenFinanceReferencesCleared, 1)
        XCTAssertGreaterThanOrEqual(report.inconsistentStatesRepaired, 2)

        // التحقق من بقاء الكيانات الصالحة دون حذف
        XCTAssertEqual(try context.fetch(FetchDescriptor<Habit>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DailyTask>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SleepLog>()).count, 1)
        let remainingTxs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        XCTAssertEqual(remainingTxs.count, 1)
        XCTAssertNil(remainingTxs.first?.categoryID)
        XCTAssertNotNil(task.completedAt)
        XCTAssertEqual(validCfg.targetCount, 1)
    }

    func testPhase2_RelationshipCleanupPreservesValidEntities() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase2.Relationships")

        let goal = Goal(title: "هدف صالح")
        let task = DailyTask(title: "مهمة صالحة", day: .now)
        let habit = Habit(name: "عادة صالحة")
        context.insert(goal)
        context.insert(task)
        context.insert(habit)

        let validLink = GoalTaskLink(goalID: goal.id, taskID: task.id)
        let orphanLink = GoalTaskLink(goalID: goal.id, taskID: UUID())
        context.insert(validLink)
        context.insert(orphanLink)
        DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults)
        DomainRelationshipService.linkHabit(UUID(), toGoalID: goal.id, defaults: defaults)
        try context.save()

        let report = DataIntegrityService.auditAndRepair(in: context, defaults: defaults)
        XCTAssertGreaterThanOrEqual(report.orphanRelationshipsRemoved, 2)

        let remainingLinks = try context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertEqual(remainingLinks.count, 1)
        XCTAssertEqual(remainingLinks.first?.taskID, task.id)
        XCTAssertEqual(DomainRelationshipService.linkedHabitIDs(forGoalID: goal.id, defaults: defaults), [habit.id])
    }

    func testPhase2_BackupV10ExportValidateAndRoundTrip() throws {
        let sourceContext = makeContext()
        let sourceDefaults = cleanDefaults("Unified.Phase2.BackupSource")
        let today = DayKey(rawValue: "2026-12-10")!

        let habit = Habit(name: "تلاوة", targetWeekdays: [1, 2, 3, 4, 5, 6, 7], createdAt: today.date())
        sourceContext.insert(habit)
        HabitLogService.insertLog(for: habit, on: today, in: sourceContext)

        let task = DailyTask(title: "مراجعة المشروع", day: today.date())
        sourceContext.insert(task)
        TaskIntelligencePersistence.save(TaskIntelligenceMeta(subtasks: [TaskSubtask(title: "مراجعة الاختبارات")]), for: task.id, defaults: sourceDefaults)

        let goal = Goal(title: "إتقان Swift")
        sourceContext.insert(goal)
        sourceContext.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))
        GoalIntelligenceStore.saveWeights(.executionFocused, for: goal.id, defaults: sourceDefaults)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: sourceDefaults) { ext in
            ext.milestones = [GoalMilestone(title: "المرحلة الأولى")]
        }

        var prefs = PlanningPreferences.default
        prefs.maxContinuousFocusMinutes = 60
        PlanningPreferencesStore.save(prefs, defaults: sourceDefaults)
        sourceDefaults.set("أحمد", forKey: AppSettingsKeys.userDisplayName)
        sourceDefaults.set("SAR", forKey: AppSettingsKeys.financeCurrencyCode)
        try sourceContext.save()

        let data = try BackupService.export(from: sourceContext, now: today.date(), defaults: sourceDefaults)
        let validation = try BackupService.validate(data)
        XCTAssertEqual(validation.version, BackupFile.currentVersion)
        XCTAssertEqual(validation.schemaVersion, 10)
        XCTAssertTrue(validation.hasIntegrityMetadata)
        XCTAssertTrue(validation.isIntegrityVerified)

        let targetContext = makeContext()
        let targetDefaults = cleanDefaults("Unified.Phase2.BackupTarget")
        let summary = try BackupService.restore(data, into: targetContext, defaults: targetDefaults)

        XCTAssertEqual(summary.habitsAdded, 1)
        XCTAssertEqual(summary.tasksAdded, 1)
        XCTAssertEqual(summary.goalsAdded, 1)
        XCTAssertEqual(summary.linksAdded, 1)
        XCTAssertEqual(TaskIntelligencePersistence.load(for: task.id, defaults: targetDefaults).subtasks.count, 1)
        XCTAssertEqual(GoalIntelligenceStore.weights(for: goal.id, defaults: targetDefaults), .executionFocused)
        XCTAssertEqual(GoalRoutinePersistence.extendedData(for: goal.id, defaults: targetDefaults).milestones.count, 1)
        XCTAssertEqual(PlanningPreferencesStore.load(defaults: targetDefaults).maxContinuousFocusMinutes, 60)
        XCTAssertEqual(targetDefaults.string(forKey: AppSettingsKeys.userDisplayName), "أحمد")
        XCTAssertEqual(targetDefaults.string(forKey: AppSettingsKeys.financeCurrencyCode), "SAR")
    }

    func testPhase2_BackupRejectsCorruptChecksumInvalidVersionAndWrongFormat() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase2.BackupErrors")

        // 1. JSON تالف
        XCTAssertThrowsError(try BackupService.restore(Data("not-json".utf8), into: context, defaults: defaults)) { error in
            XCTAssertEqual(error as? BackupService.BackupError, .unreadable)
        }

        // 2. تعديل البصمة بعد التصدير يرفض الاستيراد
        let habit = Habit(name: "عادة أصلية")
        context.insert(habit)
        try context.save()
        let validData = try BackupService.export(from: context, defaults: defaults)
        var jsonString = String(data: validData, encoding: .utf8)!
        jsonString = jsonString.replacingOccurrences(of: "عادة أصلية", with: "عادة مزورة")

        let cleanTarget = makeContext()
        let cleanDefaultsTarget = cleanDefaults("Unified.Phase2.BackupTamperedTarget")
        XCTAssertThrowsError(try BackupService.restore(Data(jsonString.utf8), into: cleanTarget, defaults: cleanDefaultsTarget)) { error in
            XCTAssertEqual(error as? BackupService.BackupError, .corruptedIntegrity)
        }
        XCTAssertTrue(try cleanTarget.fetch(FetchDescriptor<Habit>()).isEmpty)

        // 3. إصدار أحدث أو غير صالح
        let futureJSON = """
        {"format":"personal-os-backup","version":999,"exportedAt":"2026-12-10T00:00:00Z","groups":[],"habits":[],"tasks":[],"goals":[],"goalLinks":[]}
        """
        XCTAssertThrowsError(try BackupService.validate(Data(futureJSON.utf8))) { error in
            XCTAssertEqual(error as? BackupService.BackupError, .newerVersion(999))
        }

        let wrongFormatJSON = """
        {"format":"other-app","version":1,"exportedAt":"2026-12-10T00:00:00Z","groups":[],"habits":[],"tasks":[],"goals":[],"goalLinks":[]}
        """
        XCTAssertThrowsError(try BackupService.validate(Data(wrongFormatJSON.utf8))) { error in
            XCTAssertEqual(error as? BackupService.BackupError, .wrongFormat)
        }
    }

    func testPhase2_BackupIdempotentDoubleRestoreAndEmptyBackup() throws {
        let sourceContext = makeContext()
        let sourceDefaults = cleanDefaults("Unified.Phase2.DoubleSource")
        let task = DailyTask(title: "مهمة وحيدة", day: .now)
        sourceContext.insert(task)
        try sourceContext.save()

        let data = try BackupService.export(from: sourceContext, defaults: sourceDefaults)
        let targetContext = makeContext()
        let targetDefaults = cleanDefaults("Unified.Phase2.DoubleTarget")

        let first = try BackupService.restore(data, into: targetContext, defaults: targetDefaults)
        let second = try BackupService.restore(data, into: targetContext, defaults: targetDefaults)

        XCTAssertEqual(first.tasksAdded, 1)
        XCTAssertTrue(second.isEmpty)
        XCTAssertEqual(try targetContext.fetch(FetchDescriptor<DailyTask>()).count, 1)

        // نسخة فارغة
        let emptyContext = makeContext()
        let emptyData = try BackupService.export(from: emptyContext, defaults: cleanDefaults("Unified.Phase2.EmptyExport"))
        let emptySummary = try BackupService.restore(emptyData, into: makeContext(), defaults: cleanDefaults("Unified.Phase2.EmptyImport"))
        XCTAssertTrue(emptySummary.isEmpty)
    }

    func testPhase2_BackupLegacyV9WithoutIntegrityDecodesAndRestores() throws {
        let legacyV9JSON = """
        {
          "format": "personal-os-backup",
          "version": 9,
          "exportedAt": "2026-12-01T10:00:00Z",
          "groups": [],
          "habits": [],
          "tasks": [
            {
              "id": "11111111-1111-1111-1111-111111111111",
              "title": "مهمة من v9",
              "day": "2026-12-01T10:00:00Z",
              "isDone": false,
              "createdAt": "2026-12-01T10:00:00Z"
            }
          ],
          "goals": [],
          "goalLinks": []
        }
        """
        let data = Data(legacyV9JSON.utf8)
        let validation = try BackupService.validate(data)
        XCTAssertEqual(validation.version, 9)
        XCTAssertFalse(validation.hasIntegrityMetadata)

        let targetContext = makeContext()
        let summary = try BackupService.restore(data, into: targetContext, defaults: cleanDefaults("Unified.Phase2.LegacyV9"))
        XCTAssertEqual(summary.tasksAdded, 1)
    }

    func testPhase2_SchemaV10AndMigrationPlanSmoke() throws {
        XCTAssertEqual(AppSchemaV10.models.count, 24)
        XCTAssertEqual(AppMigrationPlan.schemas.count, 10)
        XCTAssertEqual(AppMigrationPlan.stages.count, 9)
    }

    func testPhase2_WidgetSyncFiltersAndHandlesFallbackNotification() throws {
        let emptyNotification = Notification(name: ModelContext.didSave)
        XCTAssertTrue(WidgetSync.shouldRefresh(for: emptyNotification))

        let context = makeContext()
        let goal = Goal(title: "هدف نشط")
        context.insert(goal)
        try context.save()

        let inputs = WidgetSync.makeGoalInputs(goals: [goal], tasks: [], links: [], habits: [])
        XCTAssertEqual(inputs.count, 1)
        XCTAssertEqual(inputs.first?.title, "هدف نشط")
    }

    // MARK: - المرحلة 3: اختبارات تكامل محركات الذكاء وجاهزية العرض (Phase 3A–3I)

    func testPhase3_CategoryA_HabitRecoveryCoordinatorUnifiesStatesAndSuppressesRestPaused() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase3.HabitCoord")
        let cal = Calendar.gregorian()
        // 2026-12-10 is Thursday (weekday 5 in Gregorian: Sun=1, Mon=2, Tue=3, Wed=4, Thu=5)
        let thursdayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!
        let today = DayKey(date: thursdayDate, calendar: cal)
        let startDay = today.adding(days: -14)

        // 1. عادة مجدولة يوم الأحد والثلاثاء فقط -> الخميس يوم راحة
        let restHabit = Habit(name: "سباحة", targetWeekdays: [1, 3], createdAt: startDay.date())
        restHabit.createdDayKey = startDay.rawValue
        context.insert(restHabit)
        restHabit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: restHabit, on: today.adding(days: -4), in: context)

        // 2. عادة متوقفة مؤقتاً
        let pausedHabit = Habit(name: "تدريب إضافي", createdAt: startDay.date())
        pausedHabit.createdDayKey = startDay.rawValue
        context.insert(pausedHabit)
        pausedHabit.seedInitialSchedulePeriod(in: context)
        pausedHabit.pause(from: today.adding(days: -2), in: context)

        // 3. عادة متعثرة تستحق خطة عودة
        let lapsedHabit = Habit(name: "قراءة مسائية", createdAt: startDay.date(), minimumVersion: "صفحة واحدة")
        lapsedHabit.createdDayKey = startDay.rawValue
        context.insert(lapsedHabit)
        lapsedHabit.seedInitialSchedulePeriod(in: context)
        for offset in 5...10 {
            HabitLogService.insertLog(for: lapsedHabit, on: today.adding(days: -offset), in: context)
        }
        try context.save()

        let snapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: [restHabit, pausedHabit, lapsedHabit],
            today: today,
            calendar: cal,
            defaults: defaults,
            now: thursdayDate
        )

        let restSnap = try XCTUnwrap(snapshots[restHabit.id])
        XCTAssertEqual(restSnap.state, .restDay)
        XCTAssertTrue(restSnap.isRestOrPausedToday)
        XCTAssertTrue(restSnap.recommendations.isEmpty)

        let pausedSnap = try XCTUnwrap(snapshots[pausedHabit.id])
        XCTAssertEqual(pausedSnap.state, .paused)
        XCTAssertTrue(pausedSnap.isRestOrPausedToday)
        XCTAssertTrue(pausedSnap.recommendations.isEmpty)

        let lapsedSnap = try XCTUnwrap(snapshots[lapsedHabit.id])
        XCTAssertFalse(lapsedSnap.isRestOrPausedToday)
        XCTAssertEqual(lapsedSnap.minimumVersionText, Optional("صفحة واحدة"))
        XCTAssertLessThanOrEqual(lapsedSnap.recommendations.count, 3)
        XCTAssertLessThanOrEqual(lapsedSnap.recommendations.filter { $0.priority == .primary }.count, 1)
    }

    func testPhase3_CategoryB_GoalIntegrationSeparatesActualProgressAndAdaptsRecommendations() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase3.GoalIntegration")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!
        let createdAt = cal.date(byAdding: .day, value: -15, to: now)!
        let targetDate = cal.date(byAdding: .day, value: 15, to: now)!

        let goal = Goal(title: "إنهاء مقرر Swift", targetDate: targetDate, createdAt: createdAt)
        context.insert(goal)

        let task = DailyTask(title: "مراجعة الدرس الأول", day: cal.date(byAdding: .day, value: -2, to: now)!)
        context.insert(task)
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))

        let habit = Habit(name: "مذاكرة يومية", createdAt: createdAt)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.linkedHabitIDs = [habit.id]
        }
        try context.save()

        let todayKey = DayKey(date: now, calendar: cal)
        let snapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: [habit],
            today: todayKey,
            calendar: cal,
            defaults: defaults,
            now: now
        )
        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            allGoals: [goal],
            tasks: [task],
            links: [GoalTaskLink(goalID: goal.id, taskID: task.id)],
            habits: [habit],
            habitSnapshots: snapshots,
            now: now,
            calendar: cal,
            defaults: defaults
        )

        // لا يخلط المهام/العادات الداعمة في التقدم الفعلي إذا لم يوجد مقياس رقمي أو مراحل
        XCTAssertNil(report.actualProgress)
        XCTAssertEqual(report.taskSummary.overdueCount, 1)

        let unified = GoalIntelligenceEngine.unifiedRecommendations(from: report, observedAt: now, calendar: cal)
        XCTAssertLessThanOrEqual(unified.count, 3)
        XCTAssertLessThanOrEqual(unified.filter { $0.priority == .primary }.count, 1)
    }

    func testPhase3_CategoryC_WeeklyReviewIntegrationUsesCoordinatorAndDeduplicates() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase3.WeeklyReview")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-11-29")!
        let weekEnd = DayKey(rawValue: "2026-12-05")!
        let now = weekEnd.date()

        let habit = Habit(name: "تلاوة", createdAt: weekStart.adding(days: -7).date())
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: habit, on: weekStart, in: context)

        let goal = Goal(title: "مشروع أسبوعي", createdAt: weekStart.adding(days: -20).date())
        context.insert(goal)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [habit],
            goals: [goal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        let unified = WeeklyReviewEngine.unifiedRecommendations(from: report, observedAt: now, calendar: cal)
        XCTAssertLessThanOrEqual(unified.count, 3)
        XCTAssertLessThanOrEqual(unified.filter { $0.priority == .primary }.count, 1)
        XCTAssertTrue(unified.allSatisfy { $0.sourceEngine == .weeklyReview && $0.observedContext == .weeklyReview })
    }

    func testPhase3_CategoryD_DailyPlannerIntegrationAndNonMutatingRebalance() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase3.DailyPlanner")
        let cal = Calendar.gregorian()
        let dayDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9, minute: 0))!
        let today = DayKey(date: dayDate, calendar: cal)

        // مهمة بدون مدة تقديرية: يجب أن تبقى estimatedDurationMinutes == nil
        let unestimatedTask = DailyTask(title: "مهمة بدون تقدير", day: dayDate)
        let estimatedTask = DailyTask(title: "مهمة محددة", day: dayDate)
        context.insert(unestimatedTask)
        context.insert(estimatedTask)
        TaskPlanMetaStore.save(.init(reminderMinutes: nil, estimatedMinutes: 60), for: estimatedTask.id, defaults: defaults)
        try context.save()

        let analysis = DailyPlannerEngine.analyzeDay(
            for: today,
            tasks: [unestimatedTask, estimatedTask],
            now: dayDate,
            calendar: cal,
            defaults: defaults
        )

        let unestimatedPlanned = analysis.plan.plannedItems.first { $0.itemID == unestimatedTask.id }
        XCTAssertNil(unestimatedPlanned?.estimatedDurationMinutes)
        XCTAssertFalse(unestimatedPlanned?.isDurationEstimated ?? true)

        let rebalance = DailyPlannerEngine.rebalanceDay(
            plan: analysis.plan,
            trigger: .availableTimeReduced,
            fromMinute: 21 * 60,
            defaults: defaults
        )
        XCTAssertFalse(rebalance.isAutomaticMutation)
        XCTAssertTrue(rebalance.protectedQuietAndSleep)

        let unified = DailyPlannerEngine.unifiedRecommendations(from: analysis, observedAt: dayDate, calendar: cal)
        XCTAssertLessThanOrEqual(unified.count, 3)
        XCTAssertLessThanOrEqual(unified.filter { $0.priority == .primary }.count, 1)
    }

    func testPhase3_CategoryE_RecommendationAggregatorDeduplicatesCapsAndFiltersExpired() throws {
        let now = Date(timeIntervalSince1970: 1_796_900_000)
        let expired = now.addingTimeInterval(-60)
        let valid = now.addingTimeInterval(3600)
        let sharedID = UUID()

        let candidates: [UnifiedRecommendation] = [
            UnifiedRecommendation(
                id: "expired-1",
                dedupKey: "expired",
                sourceEngine: .dailyPlanner,
                category: .planning,
                title: "منتهية",
                explanation: "منتهية",
                evidence: "—",
                priority: .primary,
                confidence: .high,
                basis: .observedFact,
                suggestedAction: nil,
                observedContext: .dailyPlan,
                observedAt: now,
                validUntil: expired
            ),
            UnifiedRecommendation(
                id: "dup-low",
                dedupKey: "habit:\(sharedID.uuidString):recovery",
                sourceEngine: .habitSmart,
                category: .habit,
                title: "تكرار منخفض",
                explanation: "شرح",
                evidence: "دليل",
                priority: .low,
                confidence: .medium,
                basis: .heuristicEstimate,
                suggestedAction: "إجراء",
                targetEntityID: sharedID,
                observedContext: .dailyPlan,
                observedAt: now,
                validUntil: valid
            ),
            UnifiedRecommendation(
                id: "dup-high",
                dedupKey: "habit:\(sharedID.uuidString):recovery",
                sourceEngine: .habitRecovery,
                category: .recovery,
                title: "خطة عودة أساسية",
                explanation: "شرح",
                evidence: "دليل",
                priority: .primary,
                confidence: .high,
                basis: .observedFact,
                suggestedAction: "ابدأ بالنسخة المصغرة",
                targetEntityID: sharedID,
                observedContext: .dailyPlan,
                observedAt: now,
                validUntil: valid
            ),
            UnifiedRecommendation(
                id: "sec-1",
                dedupKey: "sec-1",
                sourceEngine: .goalIntelligence,
                category: .goal,
                title: "ثانوية 1",
                explanation: "شرح",
                evidence: "دليل",
                priority: .primary,
                confidence: .high,
                basis: .observedFact,
                suggestedAction: nil,
                observedContext: .dailyPlan,
                observedAt: now,
                validUntil: valid
            ),
            UnifiedRecommendation(
                id: "sec-2",
                dedupKey: "sec-2",
                sourceEngine: .dailyPlanner,
                category: .workload,
                title: "ثانوية 2",
                explanation: "شرح",
                evidence: "دليل",
                priority: .secondary,
                confidence: .medium,
                basis: .observedFact,
                suggestedAction: nil,
                observedContext: .dailyPlan,
                observedAt: now,
                validUntil: valid
            ),
            UnifiedRecommendation(
                id: "sec-3",
                dedupKey: "sec-3",
                sourceEngine: .weeklyReview,
                category: .review,
                title: "رابعة مستبعدة",
                explanation: "شرح",
                evidence: "دليل",
                priority: .low,
                confidence: .low,
                basis: .heuristicEstimate,
                suggestedAction: nil,
                observedContext: .dailyPlan,
                observedAt: now,
                validUntil: valid
            )
        ]

        let result = RecommendationAggregator.aggregate(candidates, for: .dailyPlan, asOf: now, maxCount: 3)
        XCTAssertEqual(result.count, 3)
        XCTAssertFalse(result.contains { $0.id == "expired-1" })
        XCTAssertFalse(result.contains { $0.id == "dup-low" })
        XCTAssertTrue(result.contains { $0.id == "dup-high" })
        XCTAssertEqual(result.filter { $0.priority == .primary }.count, 1)
    }

    func testPhase3_CategoryF_PresentationStoreCachesAndInvalidatesCleanly() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.Phase3.PresentationStore")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!
        let today = DayKey(date: now, calendar: cal)

        let habit = Habit(name: "مشي", createdAt: today.adding(days: -5).date())
        let task = DailyTask(title: "مهمة يومية", day: now)
        let goal = Goal(title: "لياقة", createdAt: today.adding(days: -5).date())
        context.insert(habit)
        context.insert(task)
        context.insert(goal)
        habit.seedInitialSchedulePeriod(in: context)
        try context.save()

        let store = IntelligencePresentationStore()
        let firstHabits = store.habitPresentations(habits: [habit], today: today, calendar: cal, defaults: defaults, now: now)
        let secondHabits = store.habitPresentations(habits: [habit], today: today, calendar: cal, defaults: defaults, now: now)
        XCTAssertEqual(firstHabits, secondHabits)

        let planPres = store.dailyPlanPresentation(
            for: today,
            tasks: [task],
            habits: [habit],
            goals: [goal],
            links: [],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertTrue(planPres.hasSufficientData)

        let weeklyPres = store.weeklyReviewPresentation(
            weekContaining: now,
            habits: [habit],
            tasks: [task],
            goals: [goal],
            links: [],
            sleepLogs: [],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(weeklyPres.report.overview.weekEnd.distance(to: weeklyPres.report.overview.weekStart), -6)

        store.invalidateAll()
        XCTAssertTrue(store.cachedHabits.isEmpty)
        XCTAssertNil(store.cachedDailyPlan)
        XCTAssertNil(store.cachedWeeklyReview)
    }

    // MARK: - Phase D2: Goal progress integrity & weekly review completion

    func testD2_GoalStatusCompletionIsIdempotentAndReopenReverts() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.D2.GoalStatusLedger")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!
        let goal = Goal(title: "هدف محاسبي", createdAt: now)
        context.insert(goal)
        try context.save()

        // تعديل البيانات/التقدم الرقمي لا يمنح XP ولا يسجّل حدث إنجاز.
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 10, currentValue: 2, unit: "درس")
            ext.history.insert(GoalHistoryEvent(title: "تعديل بيانات الهدف", date: now), at: 0)
        }
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).isEmpty)

        let eventKey = "goal:\(goal.id.uuidString)"
        let first = ActivityProgressEngine.setGoalStatus(goal, to: .completed, in: context, defaults: defaults, now: now)
        XCTAssertEqual(first.xpAwarded, RewardEngine.xpPerGoal)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerGoal)

        // إعادة الحفظ بنفس الحالة لا تكرر الحدث أو المكافأة.
        let second = ActivityProgressEngine.setGoalStatus(
            goal, to: .completed, in: context, defaults: defaults,
            now: now.addingTimeInterval(60)
        )
        XCTAssertEqual(second.xpAwarded, 0)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerGoal)
        XCTAssertEqual(ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.eventKey == eventKey }.count, 1)

        // إعادة الفتح تتراجع عن الحدث والمكافأة.
        _ = ActivityProgressEngine.setGoalStatus(
            goal, to: .active, in: context, defaults: defaults,
            now: now.addingTimeInterval(120)
        )
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.eventKey == eventKey }.isEmpty)

        // الإكمال مجدداً يعيد تفعيل المعاملة دون إنشاء حدث مكرر.
        let third = ActivityProgressEngine.setGoalStatus(
            goal, to: .completed, in: context, defaults: defaults,
            now: now.addingTimeInterval(180)
        )
        XCTAssertEqual(third.xpAwarded, RewardEngine.xpPerGoal)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerGoal)
        XCTAssertEqual(ActivityLedgerPersistence.loadEvents(defaults: defaults).filter { $0.eventKey == eventKey }.count, 1)
    }

    func testD2_MetadataEditPreservesHabitLinksWithoutActivity() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.D2.MetadataHabitLinks")
        let now = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!

        let goal = Goal(title: "هدف بعادات مرتبطة", createdAt: now)
        let habit = Habit(name: "عادة مرتبطة", createdAt: now)
        context.insert(goal)
        context.insert(habit)
        try context.save()

        XCTAssertTrue(DomainRelationshipService.linkHabit(habit.id, toGoalID: goal.id, defaults: defaults))

        // المسار الجديد لتعديل البيانات لا يعيد ضبط linkedHabitIDs.
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.target = GoalMeasurableTarget(targetValue: 30, currentValue: 5, unit: "صفحة")
            ext.history.insert(GoalHistoryEvent(title: "تعديل البيانات", date: now), at: 0)
        }

        let ext = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
        XCTAssertEqual(ext.linkedHabitIDs, [habit.id])
        XCTAssertEqual(ext.target?.currentValue, 5)
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).isEmpty)
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), 0)
    }

    func testD2_MilestoneDeleteAndGoalDeleteCleanOnlyGoalEvents() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.D2.GoalEventCleanup")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!

        let goal = Goal(title: "هدف أحداث", createdAt: now)
        let otherGoal = Goal(title: "هدف آخر", createdAt: now)
        context.insert(goal)
        context.insert(otherGoal)
        try context.save()

        let m1 = GoalMilestone(title: "معلم أول")
        let m2 = GoalMilestone(title: "معلم ثانٍ")
        GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
            ext.milestones = [m1, m2]
        }

        _ = ActivityProgressEngine.toggleGoalMilestone(m1.id, for: goal.id, defaults: defaults, now: now)
        _ = ActivityProgressEngine.toggleGoalMilestone(m2.id, for: goal.id, defaults: defaults, now: now)
        _ = ActivityProgressEngine.setGoalStatus(goal, to: .completed, in: context, defaults: defaults, now: now)
        _ = ActivityProgressEngine.setGoalStatus(otherGoal, to: .completed, in: context, defaults: defaults, now: now)

        let m1Key = "goal_milestone:\(goal.id.uuidString):\(m1.id.uuidString)"
        let m2Key = "goal_milestone:\(goal.id.uuidString):\(m2.id.uuidString)"
        XCTAssertTrue(ActivityLedgerPersistence.loadEvents(defaults: defaults).contains { $0.eventKey == m1Key })
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerGoal * 2)

        XCTAssertTrue(ActivityProgressEngine.deleteGoalMilestone(m1.id, for: goal.id, defaults: defaults))
        let afterMilestoneDelete = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        XCTAssertFalse(afterMilestoneDelete.contains { $0.eventKey == m1Key })
        XCTAssertTrue(afterMilestoneDelete.contains { $0.eventKey == m2Key })

        ActivityProgressEngine.cleanupOrphansForDeletedGoal(id: goal.id, defaults: defaults)
        let remaining = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        XCTAssertFalse(remaining.contains { $0.eventKey == m2Key })
        XCTAssertFalse(remaining.contains { $0.eventKey == "goal:\(goal.id.uuidString)" })
        XCTAssertTrue(remaining.contains { $0.eventKey == "goal:\(otherGoal.id.uuidString)" })
        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), RewardEngine.xpPerGoal)
        XCTAssertNil(GoalRoutinePersistence.load(defaults: defaults).goalExtras[goal.id.uuidString])
    }

    func testD2_ActualProgressSeparatesDirectFromSupportingSignals() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.D2.ActualVsSupporting")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        let created = cal.date(byAdding: .day, value: -5, to: now)!

        let goal = Goal(title: "قراءة كتاب", targetDate: cal.date(byAdding: .day, value: 20, to: now), createdAt: created)
        let task = DailyTask(title: "مهمة داعمة", day: now)
        let habit = Habit(name: "عادة داعمة", createdAt: cal.date(byAdding: .day, value: -10, to: now)!)
        habit.createdDayKey = DayKey(date: cal.date(byAdding: .day, value: -10, to: now)!, calendar: cal).rawValue
        context.insert(goal)
        context.insert(task)
        context.insert(habit)
        try context.save()

        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults, now: now)
        habit.seedInitialSchedulePeriod(in: context)
        _ = ActivityProgressEngine.markHabitCompleted(
            habit,
            on: DayKey(date: now, calendar: cal),
            source: "test",
            in: context,
            defaults: defaults,
            now: now
        )
        try context.save()

        let link = GoalTaskLink(goalID: goal.id, taskID: task.id)
        let extended = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 0, unit: "صفحة"),
            linkedHabitIDs: [habit.id]
        )
        let report = GoalIntelligenceEngine.analyze(
            goal: goal,
            tasks: [task],
            links: [link],
            habits: [habit],
            extended: extended,
            now: now,
            calendar: cal,
            defaults: defaults
        )

        XCTAssertEqual(report.actualProgress ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(report.taskSummary.completedCount, 1)
        XCTAssertGreaterThan(
            GoalIntelligenceEngine.weightedFraction(
                for: goal,
                tasks: [task],
                links: [link],
                habits: [habit],
                extended: extended,
                today: DayKey(date: now, calendar: cal),
                defaults: defaults
            ),
            0
        )
    }

    func testD2_WeeklyReviewCompletionPersistsPerWeek() throws {
        let defaults = cleanDefaults("Unified.D2.WeeklyCompletion")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let otherWeekStart = DayKey(rawValue: "2026-11-29")!
        let completedAt = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 18, minute: 0))!

        XCTAssertNil(AnalyticsCenterEngine.reviewCompletionDate(forWeekStarting: weekStart, defaults: defaults))
        AnalyticsCenterEngine.markWeekReviewed(weekStart, at: completedAt, defaults: defaults)

        XCTAssertEqual(
            AnalyticsCenterEngine.reviewCompletionDate(forWeekStarting: weekStart, defaults: defaults),
            completedAt
        )
        XCTAssertTrue(AnalyticsCenterEngine.isWeekReviewed(weekStart, defaults: defaults))
        XCTAssertFalse(AnalyticsCenterEngine.isWeekReviewed(otherWeekStart, defaults: defaults))

        // إعادة القراءة تحاكي إعادة تشغيل التطبيق: الحالة محفوظة في UserDefaults.
        XCTAssertEqual(
            AnalyticsCenterEngine.loadReviewCompletions(defaults: defaults)[weekStart.rawValue],
            completedAt
        )

        AnalyticsCenterEngine.unmarkWeekReviewed(weekStart, defaults: defaults)
        XCTAssertNil(AnalyticsCenterEngine.reviewCompletionDate(forWeekStarting: weekStart, defaults: defaults))
    }

    func testD2_UnifiedWeeklyRecommendationsAreCappedWithSinglePrimary() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Unified.D2.WeeklyUnifiedRecs")
        let cal = Calendar.gregorian()
        let weekStart = DayKey(rawValue: "2026-12-06")!
        let weekEnd = DayKey(rawValue: "2026-12-12")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12, minute: 0))!

        let goal = Goal(
            title: "هدف متأخر",
            targetDate: cal.date(byAdding: .day, value: -1, to: now),
            createdAt: cal.date(byAdding: .day, value: -15, to: now)!
        )
        let habit = Habit(name: "عادة متراجعة", createdAt: cal.date(byAdding: .day, value: -15, to: now)!)
        habit.createdDayKey = weekStart.adding(days: -10).rawValue
        let t1 = DailyTask(title: "متأخرة 1", day: cal.date(byAdding: .day, value: -3, to: now)!)
        let t2 = DailyTask(title: "متأخرة 2", day: cal.date(byAdding: .day, value: -2, to: now)!)
        context.insert(goal)
        context.insert(habit)
        context.insert(t1)
        context.insert(t2)
        habit.seedInitialSchedulePeriod(in: context)
        HabitLogService.insertLog(for: habit, on: weekStart, in: context)
        try context.save()

        let report = WeeklyReviewEngine.analyze(
            startDay: weekStart,
            endDay: weekEnd,
            habits: [habit],
            tasks: [t1, t2],
            goals: [goal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        let unified = WeeklyReviewEngine.unifiedRecommendations(from: report, observedAt: now, calendar: cal)

        XCTAssertLessThanOrEqual(unified.count, 3)
        XCTAssertLessThanOrEqual(unified.filter { $0.priority == .primary }.count, 1)
        XCTAssertTrue(unified.allSatisfy(\.isOptional))
        XCTAssertTrue(unified.allSatisfy { !$0.evidence.isEmpty })
    }
}
