import XCTest
import SwiftData
@testable import PersonalOS

/// Phase 09 — pause/skip, habit strength, and backup export/import.
@MainActor
final class Phase09FeaturesTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var calendar: Calendar!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = AppModelContainer.make(inMemory: true)
        context = container.mainContext

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        calendar.locale = Locale(identifier: "ar_SA")
        calendar.firstWeekday = 1
        self.calendar = calendar
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
        calendar = nil
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    private func key(_ year: Int, _ month: Int, _ day: Int) -> DayKey {
        DayKey(year: year, month: month, day: day)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @discardableResult
    private func makeHabit(in context: ModelContext? = nil, name: String = "عادة", created: DayKey) -> Habit {
        let target = context ?? self.context!
        let habit = Habit(name: name, createdAt: created.date(in: calendar.timeZone))
        habit.createdDayKey = created.rawValue
        target.insert(habit)
        habit.seedInitialSchedulePeriod(in: target)
        return habit
    }

    private func addLog(_ habit: Habit, _ day: DayKey, in context: ModelContext? = nil) {
        let target = context ?? self.context!
        let log = HabitLog(dayKey: day, timeZone: calendar.timeZone)
        target.insert(log)
        log.habit = habit
    }

    // MARK: - Pause

    func testPauseHidesFutureDaysButKeepsHistory() {
        let habit = makeHabit(created: key(2026, 1, 1))
        addLog(habit, key(2026, 1, 5))

        habit.pause(from: key(2026, 1, 10), in: context)

        XCTAssertTrue(habit.isScheduled(on: key(2026, 1, 9)))
        XCTAssertFalse(habit.isScheduled(on: key(2026, 1, 10)))
        XCTAssertFalse(habit.isScheduled(on: key(2026, 1, 20)))
        XCTAssertTrue(habit.isPaused(on: key(2026, 1, 12)))
        XCTAssertTrue(habit.isCompleted(on: key(2026, 1, 5)))
    }

    func testResumeRestoresOriginalWeekdays() {
        let habit = makeHabit(created: key(2026, 1, 1))
        habit.pause(from: key(2026, 1, 10), in: context)
        habit.resume(on: key(2026, 1, 15), in: context)

        XCTAssertTrue(habit.isPaused(on: key(2026, 1, 14)))
        XCTAssertFalse(habit.isPaused(on: key(2026, 1, 15)))
        XCTAssertTrue(habit.isScheduled(on: key(2026, 1, 16)))
        XCTAssertEqual(habit.targetWeekdays, [1, 2, 3, 4, 5, 6, 7])
    }

    func testResumeWhenNotPausedDoesNothing() {
        let habit = makeHabit(created: key(2026, 1, 1))
        let before = habit.schedulePeriods.count
        habit.resume(on: key(2026, 1, 10), in: context)
        XCTAssertEqual(habit.schedulePeriods.count, before)
    }

    // MARK: - Skip

    func testSkipDoesNotBreakStreakAndReturnsNextDay() {
        let habit = makeHabit(created: key(2026, 1, 1))
        for day in 6...10 { addLog(habit, key(2026, 1, day)) }

        habit.skip(day: key(2026, 1, 11), in: context)
        addLog(habit, key(2026, 1, 12))

        XCTAssertFalse(habit.isScheduled(on: key(2026, 1, 11)))
        XCTAssertTrue(habit.isSkipped(on: key(2026, 1, 11)))
        XCTAssertTrue(habit.isScheduled(on: key(2026, 1, 12)))
        XCTAssertEqual(habit.currentStreak(today: key(2026, 1, 12)), 6)
    }

    func testSkipIgnoresCompletedDay() {
        let habit = makeHabit(created: key(2026, 1, 1))
        addLog(habit, key(2026, 1, 11))
        habit.skip(day: key(2026, 1, 11), in: context)
        XCTAssertTrue(habit.isScheduled(on: key(2026, 1, 11)))
    }

    func testPausedDaysAreNotCountedAsMissed() {
        let habit = makeHabit(created: key(2026, 1, 1))
        addLog(habit, key(2026, 1, 1))
        habit.pause(from: key(2026, 1, 2), in: context)

        let summary = habit.completionSummary(lastDays: 7, endingOn: key(2026, 1, 7))
        XCTAssertEqual(summary.missed, 0)
    }

    // MARK: - Strength

    func testStrengthRisesWithConsistencyAndIsZeroWithoutLogs() {
        let strong = makeHabit(name: "قوية", created: key(2026, 1, 1))
        for day in 1...10 { addLog(strong, key(2026, 1, day)) }
        let empty = makeHabit(name: "فارغة", created: key(2026, 1, 1))

        XCTAssertGreaterThan(strong.strength(today: key(2026, 1, 10)), 0.4)
        XCTAssertEqual(empty.strength(today: key(2026, 1, 10)), 0, accuracy: 0.0001)
    }

    func testStrengthDropsGentlyAfterMissedDays() {
        let habit = makeHabit(created: key(2026, 1, 1))
        for day in 1...30 { addLog(habit, key(2026, 1, day)) }

        let before = habit.strength(today: key(2026, 1, 30))
        let afterTwoMisses = habit.strength(today: key(2026, 2, 2))

        XCTAssertLessThan(afterTwoMisses, before)
        XCTAssertGreaterThan(afterTwoMisses, before * 0.7)
    }

    // MARK: - Backup

    func testBackupRoundTripAndIdempotentMerge() throws {
        let group = ItemGroup(name: "صباحي", icon: "sun.max.fill", colorName: "orange", sortOrder: 0)
        context.insert(group)

        let habit = makeHabit(name: "قراءة", created: key(2026, 1, 1))
        habit.groupID = group.id
        habit.identity = "قارئ"
        for day in 1...5 { addLog(habit, key(2026, 1, day)) }

        let task = DailyTask(title: "مهمة", day: date(2026, 1, 6), groupID: group.id)
        context.insert(task)
        let goal = Goal(title: "هدف", details: "تفاصيل")
        context.insert(goal)
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))
        try context.save()

        let data = try BackupService.export(from: context)

        let otherContainer = AppModelContainer.make(inMemory: true)
        let other = otherContainer.mainContext

        let first = try BackupService.restore(data, into: other)
        XCTAssertEqual(first.habitsAdded, 1)
        XCTAssertEqual(first.logsAdded, 5)
        XCTAssertEqual(first.tasksAdded, 1)
        XCTAssertEqual(first.goalsAdded, 1)
        XCTAssertEqual(first.linksAdded, 1)

        let restored = try other.fetch(FetchDescriptor<Habit>())
        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored.first?.identity, "قارئ")
        XCTAssertEqual(restored.first?.logs.count, 5)
        XCTAssertEqual(restored.first?.id, habit.id)

        let second = try BackupService.restore(data, into: other)
        XCTAssertTrue(second.isEmpty)
        XCTAssertEqual(try other.fetch(FetchDescriptor<HabitLog>()).count, 5)
    }

    func testRestoreRejectsForeignFile() {
        let junk = Data("{\"hello\": 1}".utf8)
        XCTAssertThrowsError(try BackupService.restore(junk, into: context))

        let wrong = Data("{\"format\":\"other\",\"version\":1,\"exportedAt\":\"2026-01-01T00:00:00Z\",\"groups\":[],\"habits\":[],\"tasks\":[],\"goals\":[],\"goalLinks\":[]}".utf8)
        XCTAssertThrowsError(try BackupService.restore(wrong, into: context))
    }
}
