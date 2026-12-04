import XCTest
import SwiftData
@testable import PersonalOS

/// Phase 10 — counted habits, day notes, task priority, backup v2, V4 schema.
@MainActor
final class Phase10Tests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = AppModelContainer.make(inMemory: true)
        context = container.mainContext
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
        try super.tearDownWithError()
    }

    private func key(_ year: Int, _ month: Int, _ day: Int) -> DayKey {
        DayKey(year: year, month: month, day: day)
    }

    private func makeHabit(name: String = "ماء", created: DayKey = DayKey(year: 2026, month: 1, day: 1)) -> Habit {
        let habit = Habit(name: name)
        habit.createdDayKey = created.rawValue
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        return habit
    }

    // MARK: - Counted habits

    func testCountedHabitCompletesOnlyAtTarget() {
        let habit = makeHabit()
        HabitProgressService.setConfig(counted: true, target: 3, unit: "كوب", for: habit, in: context)
        let day = key(2026, 1, 10)

        HabitProgressService.increment(for: habit, on: day, in: context)
        HabitProgressService.increment(for: habit, on: day, in: context)
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: day, in: context), 2)
        XCTAssertFalse(habit.isCompleted(on: day))

        HabitProgressService.increment(for: habit, on: day, in: context)
        XCTAssertTrue(habit.isCompleted(on: day))
    }

    func testDroppingBelowTargetRemovesCompletion() {
        let habit = makeHabit()
        HabitProgressService.setConfig(counted: true, target: 2, unit: "", for: habit, in: context)
        let day = key(2026, 1, 10)

        HabitProgressService.setCount(2, for: habit, on: day, in: context)
        XCTAssertTrue(habit.isCompleted(on: day))

        HabitProgressService.increment(by: -1, for: habit, on: day, in: context)
        XCTAssertFalse(habit.isCompleted(on: day))
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: day, in: context), 1)
    }

    func testCountNeverGoesNegative() {
        let habit = makeHabit()
        HabitProgressService.setConfig(counted: true, target: 2, unit: "", for: habit, in: context)
        HabitProgressService.increment(by: -5, for: habit, on: key(2026, 1, 10), in: context)
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: key(2026, 1, 10), in: context), 0)
    }

    func testToggleKeepsCountAndLogConsistent() {
        let habit = makeHabit()
        HabitProgressService.setConfig(counted: true, target: 4, unit: "", for: habit, in: context)
        let day = key(2026, 1, 10)

        habit.toggle(on: day, in: context)
        XCTAssertTrue(habit.isCompleted(on: day))
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: day, in: context), 4)

        habit.toggle(on: day, in: context)
        XCTAssertFalse(habit.isCompleted(on: day))
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: day, in: context), 0)
    }

    func testSwitchingBackToYesNoRemovesConfigOnly() {
        let habit = makeHabit()
        HabitProgressService.setConfig(counted: true, target: 2, unit: "", for: habit, in: context)
        HabitProgressService.setConfig(counted: false, target: 2, unit: "", for: habit, in: context)
        XCTAssertNil(HabitProgressService.config(for: habit.id, in: context))
    }

    func testPlainHabitIsUnaffected() {
        let habit = makeHabit()
        let day = key(2026, 1, 10)
        habit.toggle(on: day, in: context)
        XCTAssertTrue(habit.isCompleted(on: day))
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: day, in: context), 0)
    }

    // MARK: - Notes

    func testNoteRoundTripAndEmptyNoteDeletesRow() throws {
        let habit = makeHabit()
        let day = key(2026, 1, 10)

        HabitProgressService.setNote("  كان يوماً جيداً  ", for: habit.id, on: day, in: context)
        XCTAssertEqual(HabitProgressService.note(for: habit.id, on: day, in: context), "كان يوماً جيداً")

        HabitProgressService.setNote("", for: habit.id, on: day, in: context)
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<HabitProgressEntry>()).count, 0)
    }

    // MARK: - Delete and undo

    func testSnapshotRestoresConfigAndProgress() throws {
        let habit = makeHabit()
        HabitProgressService.setConfig(counted: true, target: 5, unit: "صفحة", for: habit, in: context)
        HabitProgressService.setCount(5, for: habit, on: key(2026, 1, 10), in: context)
        HabitProgressService.setNote("ملاحظة", for: habit.id, on: key(2026, 1, 11), in: context)
        try context.save()

        let snapshot = DeletedHabitSnapshot(habit, context: context)
        HabitProgressService.deleteData(for: habit.id, in: context)
        context.delete(habit)
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<HabitConfig>()).count, 0)

        let restored = snapshot.restore(in: context)
        try context.save()

        XCTAssertEqual(HabitProgressService.target(for: restored.id, in: context), 5)
        XCTAssertEqual(HabitProgressService.count(for: restored.id, on: key(2026, 1, 10), in: context), 5)
        XCTAssertEqual(HabitProgressService.note(for: restored.id, on: key(2026, 1, 11), in: context), "ملاحظة")
    }

    // MARK: - Task priority

    func testPrioritySetChangeAndClear() throws {
        let task = DailyTask(title: "مهمة", day: .now)
        context.insert(task)

        TaskPriorityService.set(.high, for: task.id, in: context)
        XCTAssertEqual(TaskPriorityService.priority(for: task.id, in: context), .high)

        TaskPriorityService.set(.low, for: task.id, in: context)
        XCTAssertEqual(TaskPriorityService.priority(for: task.id, in: context), .low)

        TaskPriorityService.set(.none, for: task.id, in: context)
        try context.save()
        XCTAssertEqual(TaskPriorityService.priority(for: task.id, in: context), .none)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TaskMeta>()).count, 0)
    }

    func testDeletedTaskSnapshotKeepsPriority() throws {
        let task = DailyTask(title: "مهمة", day: .now)
        context.insert(task)
        let snapshot = DeletedTaskSnapshot(task, priority: .medium)
        context.delete(task)

        let restored = snapshot.restore(in: context)
        try context.save()
        XCTAssertEqual(TaskPriorityService.priority(for: restored.id, in: context), .medium)
    }

    // MARK: - Backup v2

    func testBackupV2CarriesCountedHabitNotesAndPriority() throws {
        let habit = makeHabit(name: "قراءة")
        HabitProgressService.setConfig(counted: true, target: 10, unit: "صفحة", for: habit, in: context)
        HabitProgressService.setCount(4, for: habit, on: key(2026, 1, 10), in: context)
        HabitProgressService.setNote("جميل", for: habit.id, on: key(2026, 1, 10), in: context)

        let task = DailyTask(title: "مهمة", day: .now)
        context.insert(task)
        TaskPriorityService.set(.high, for: task.id, in: context)
        try context.save()

        let data = try BackupService.export(from: context)

        let otherContainer = AppModelContainer.make(inMemory: true)
        let other = otherContainer.mainContext
        try BackupService.restore(data, into: other)

        let restoredHabits = try other.fetch(FetchDescriptor<Habit>())
        XCTAssertEqual(restoredHabits.count, 1)
        let restored = try XCTUnwrap(restoredHabits.first)
        XCTAssertEqual(HabitProgressService.target(for: restored.id, in: other), 10)
        XCTAssertEqual(HabitProgressService.count(for: restored.id, on: key(2026, 1, 10), in: other), 4)
        XCTAssertEqual(HabitProgressService.note(for: restored.id, on: key(2026, 1, 10), in: other), "جميل")
        XCTAssertEqual(TaskPriorityService.priority(for: task.id, in: other), .high)
    }

    func testVersionOneBackupStillImports() throws {
        let json = """
        {"format":"personal-os-backup","version":1,"exportedAt":"2026-01-01T00:00:00Z",
         "groups":[],"tasks":[],"goals":[],"goalLinks":[],
         "habits":[{"id":"11111111-1111-1111-1111-111111111111","name":"قديمة","icon":"star.fill",
         "colorName":"blue","createdAt":"2026-01-01T00:00:00Z","createdDayKey":"2026-01-01",
         "targetWeekdays":[1,2,3,4,5,6,7],"identity":"","cue":"","minimumVersion":"",
         "schedulePeriods":[],"logDays":["2026-01-02"]}]}
        """
        let summary = try BackupService.restore(Data(json.utf8), into: context)
        XCTAssertEqual(summary.habitsAdded, 1)
        XCTAssertEqual(summary.logsAdded, 1)
    }

    // MARK: - Schema

    func testSchemaV3IsFrozenAndV4AddsThreeEntities() {
        XCTAssertEqual(AppSchemaV3.models.count, 7)
        XCTAssertEqual(AppSchemaV4.models.count, 10)
    }

    // MARK: - Phase 08: Gamification & Rewards

    func testRewardLevelProgressionAndXPThresholds() {
        XCTAssertEqual(RewardLevel.from(xp: 0).level, 1)
        XCTAssertEqual(RewardLevel.from(xp: 99).level, 1)
        XCTAssertEqual(RewardLevel.from(xp: 100).level, 2)
        XCTAssertEqual(RewardLevel.from(xp: 300).level, 3)
        XCTAssertEqual(RewardLevel.from(xp: 600).level, 4)
        XCTAssertGreaterThan(RewardLevel.from(xp: 150).progressFraction, 0)
    }

    func testRewardEngineRewardsConsistencyWithoutPunishingRestDays() throws {
        let suiteName = "Phase08Test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let today = key(2026, 2, 10)
        let habit = makeHabit(name: "قراءة", created: key(2026, 2, 1))
        // 3 consecutive days completed, then 1 missed day, then paused rest day, then completed today.
        habit.toggle(on: key(2026, 2, 5), in: context)
        habit.toggle(on: key(2026, 2, 6), in: context)
        habit.toggle(on: key(2026, 2, 7), in: context)
        habit.pause(from: key(2026, 2, 9), in: context)
        habit.resume(on: today, in: context)
        habit.toggle(on: today, in: context)

        let summary = RewardEngine.evaluate(
            habits: [habit],
            tasks: [],
            goals: [],
            today: today,
            defaults: defaults
        )

        XCTAssertGreaterThanOrEqual(summary.totalXP, 4 * RewardEngine.xpPerHabitLog)
        XCTAssertTrue(summary.badges.first { $0.id == "first_step" }?.isUnlocked == true)
        XCTAssertTrue(summary.badges.first { $0.id == "consistency_3" }?.isUnlocked == true)
        XCTAssertEqual(summary.records.totalActiveDays, 4)
        XCTAssertEqual(summary.gardenStage, .sprout)
    }

    func testMissingDayNeverLosesPeakXPOrUnlockedBadges() throws {
        let suiteName = "Phase08NoLoss-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let day1 = key(2026, 3, 1)
        let habit = makeHabit(name: "مشي", created: day1)
        habit.toggle(on: day1, in: context)

        let first = RewardEngine.evaluate(habits: [habit], tasks: [], goals: [], today: day1, defaults: defaults)
        XCTAssertTrue(first.badges.first { $0.id == "first_step" }?.isUnlocked == true)
        XCTAssertFalse(first.history.isEmpty)

        // Simulate missing day2 and toggling off on day1 — unlocked badge & peakXP remain preserved.
        habit.toggle(on: day1, in: context)
        let afterMiss = RewardEngine.evaluate(habits: [habit], tasks: [], goals: [], today: key(2026, 3, 2), defaults: defaults)
        XCTAssertGreaterThanOrEqual(afterMiss.totalXP, first.totalXP)
        XCTAssertTrue(afterMiss.badges.first { $0.id == "first_step" }?.isUnlocked == true)
        XCTAssertEqual(afterMiss.gardenStage, first.gardenStage)
    }

    // MARK: - Phase 05: Goals & Routines

    func testGoalStatusesAndOverdueRules() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let goal = Goal(title: "هدف", targetDate: yesterday)
        XCTAssertTrue(goal.isTargetOverdue())

        goal.status = .paused
        XCTAssertTrue(goal.isPaused)
        XCTAssertFalse(goal.isTargetOverdue())

        goal.status = .archived
        XCTAssertTrue(goal.isArchived)
        XCTAssertFalse(goal.isTargetOverdue())
    }

    func testGoalMeasurableTargetMilestonesAndCombinedProgress() {
        let goal = Goal(title: "قراءة 10 كتب")
        context.insert(goal)
        let habit = makeHabit(name: "قراءة")
        let today = DayKey.today(calendar: .gregorian())
        habit.toggle(on: today, in: context)

        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 5, unit: "كتاب"),
            milestones: [
                GoalMilestone(title: "خطوة 1", isCompleted: true),
                GoalMilestone(title: "خطوة 2", isCompleted: false)
            ],
            linkedHabitIDs: [habit.id]
        )

        let combined = GoalSmartEngine.combinedFraction(
            for: goal,
            tasks: [],
            links: [],
            habits: [habit],
            extended: ext,
            today: today
        )
        XCTAssertGreaterThan(combined, 0.3)
        XCTAssertLessThan(combined, 1.0)
    }

    func testGoalSmartRecommendationsAndSmallStepBreakdown() {
        let habit = makeHabit(name: "قراءة يومية")
        let recs = GoalSmartEngine.recommendedGoals(from: [habit], existingGoals: [])
        XCTAssertFalse(recs.isEmpty)

        let steps = GoalSmartEngine.smallStepBreakdown(for: "تعلم البرمجة")
        XCTAssertEqual(steps.count, 4)
    }

    func testRoutineValidationScheduleStepCompletionSkipAndTemplates() throws {
        let suiteName = "Phase05Routine-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let step1 = RoutineStep(title: "ماء", durationMinutes: 2)
        let step2 = RoutineStep(title: "تمدد", durationMinutes: 5)
        let routine = Routine(
            title: "صباحي",
            kind: .morning,
            weekdays: [1, 2, 3, 4, 5],
            steps: [step1, step2]
        )

        XCTAssertTrue(routine.validate())
        XCTAssertEqual(routine.totalDurationMinutes, 7)

        let day = key(2026, 4, 5) // Sunday (weekday 1)
        XCTAssertTrue(routine.isScheduled(on: day))

        _ = RoutineEngine.toggleStep(step1.id, in: routine, on: day, defaults: defaults)
        let log = RoutineEngine.skipStep(step2.id, in: routine, on: day, defaults: defaults)
        XCTAssertTrue(log.isComplete(for: routine))
        XCTAssertEqual(log.fraction(for: routine), 1.0, accuracy: 0.001)

        RoutineEngine.saveAsTemplate(routine, defaults: defaults)
        let saved = GoalRoutinePersistence.load(defaults: defaults).routines
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(saved[0].isTemplate)
    }

    // MARK: - Phase 04: Habit Management

    func testDurationAndNegativeHabitKinds() {
        let reading = makeHabit(name: "قراءة")
        HabitProgressService.setConfig(kind: .duration, target: 20, unit: "", for: reading, in: context)
        let day = key(2026, 4, 10)

        XCTAssertEqual(HabitProgressService.kind(for: reading.id, in: context), .duration)
        XCTAssertEqual(HabitProgressService.config(for: reading.id, in: context)?.unit, "دقيقة")

        HabitProgressService.setCount(10, for: reading, on: day, in: context)
        XCTAssertFalse(reading.isCompleted(on: day))
        HabitProgressService.setCount(20, for: reading, on: day, in: context)
        XCTAssertTrue(reading.isCompleted(on: day))

        let noSugar = makeHabit(name: "تجنب السكر")
        HabitProgressService.setConfig(kind: .negative, target: 1, unit: "", for: noSugar, in: context)
        XCTAssertEqual(HabitProgressService.kind(for: noSugar.id, in: context), .negative)
        noSugar.toggle(on: day, in: context)
        XCTAssertTrue(noSugar.isCompleted(on: day))
    }

    func testArchiveAndUnarchivePreservesHistory() throws {
        let suiteName = "Phase04Archive-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let habit = makeHabit(name: "تأمل")
        let day = key(2026, 4, 11)
        habit.toggle(on: day, in: context)
        XCTAssertTrue(habit.isCompleted(on: day))

        HabitManagementPersistence.setArchived(true, for: habit.id, defaults: defaults)
        XCTAssertTrue(HabitManagementPersistence.isArchived(habit.id, defaults: defaults))
        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: day, today: day, defaults: defaults), .archived)

        HabitManagementPersistence.setArchived(false, for: habit.id, defaults: defaults)
        XCTAssertFalse(HabitManagementPersistence.isArchived(habit.id, defaults: defaults))
        XCTAssertTrue(habit.isCompleted(on: day))
        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: day, today: day, defaults: defaults), .completed)
    }

    func testFlexibleWeeklyGoalProgress() throws {
        let suiteName = "Phase04Weekly-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let habit = makeHabit(name: "جري", created: key(2026, 4, 1))
        HabitManagementPersistence.setWeeklyTarget(3, for: habit.id, defaults: defaults)

        habit.toggle(on: key(2026, 4, 6), in: context)
        habit.toggle(on: key(2026, 4, 8), in: context)

        let progress = HabitProgressService.weeklyProgress(for: habit, endingOn: key(2026, 4, 10), defaults: defaults)
        XCTAssertEqual(progress?.done, 2)
        XCTAssertEqual(progress?.target, 3)
    }

    func testDayStatusDistinguishesCompletedSkippedMissedAndPlannedRest() throws {
        let suiteName = "Phase04Status-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let habit = makeHabit(name: "تمرين", created: key(2026, 4, 1))
        let completedDay = key(2026, 4, 2)
        let skippedDay = key(2026, 4, 3)
        let missedDay = key(2026, 4, 4)
        let restDay = key(2026, 4, 10) // Friday (weekday 6)
        let today = key(2026, 4, 11)

        habit.toggle(on: completedDay, in: context)
        habit.skip(day: skippedDay, in: context)
        HabitManagementPersistence.setPlannedRestWeekdays([restDay.weekday], for: habit.id, defaults: defaults)

        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: completedDay, today: today, defaults: defaults), .completed)
        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: skippedDay, today: today, defaults: defaults), .skipped)
        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: missedDay, today: today, defaults: defaults), .missed)
        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: restDay, today: today, defaults: defaults), .plannedRest)
        XCTAssertEqual(HabitProgressService.dayStatus(for: habit, on: today, today: today, defaults: defaults), .pending)
    }

    func testCorrectingPreviousEntryUpdatesCountNoteAndCompletion() {
        let habit = makeHabit(name: "شرب ماء", created: key(2026, 4, 1))
        HabitProgressService.setConfig(kind: .counted, target: 4, unit: "كوب", for: habit, in: context)
        let pastDay = key(2026, 4, 5)

        HabitProgressService.correctEntry(for: habit, on: pastDay, count: 4, note: "تم التعويض", in: context)
        XCTAssertTrue(habit.isCompleted(on: pastDay))
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: pastDay, in: context), 4)
        XCTAssertEqual(HabitProgressService.note(for: habit.id, on: pastDay, in: context), "تم التعويض")

        HabitProgressService.correctEntry(for: habit, on: pastDay, completed: false, count: 2, in: context)
        XCTAssertFalse(habit.isCompleted(on: pastDay))
        XCTAssertEqual(HabitProgressService.count(for: habit.id, on: pastDay, in: context), 2)
    }

    func testDuplicateCompletionRecordPrevented() {
        let habit = makeHabit(name: "مشي", created: key(2026, 4, 1))
        let day = key(2026, 4, 5)

        HabitLogService.insertLog(for: habit, on: day, in: context)
        HabitLogService.insertLog(for: habit, on: day, in: context)
        HabitLogService.dedupe(habit, in: context)

        let countForDay = habit.logs.filter { $0.dayKey == day.rawValue }.count
        XCTAssertEqual(countForDay, 1)
    }
}
