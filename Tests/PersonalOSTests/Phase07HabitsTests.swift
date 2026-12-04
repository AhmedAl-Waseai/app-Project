import XCTest
import SwiftData
@testable import PersonalOS

/// Phase 07 — Habits experience tests.
///
/// Covers the new completion summary, the "repair last missed day" helper, and
/// the next-scheduled-day hint. All logging still goes through
/// `HabitLogService` via `Habit.toggle`.
@MainActor
final class Phase07HabitsTests: XCTestCase {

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

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @discardableResult
    private func makeHabit(
        createdAt: Date,
        weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    ) -> Habit {
        let habit = Habit(name: "عادة", targetWeekdays: weekdays, createdAt: createdAt)
        habit.createdDayKey = DayKey(date: createdAt, calendar: calendar).rawValue
        context.insert(habit)
        return habit
    }

    private func addLog(to habit: Habit, on date: Date) {
        let key = DayKey(date: date, calendar: calendar)
        let log = HabitLog(dayKey: key, timeZone: calendar.timeZone)
        context.insert(log)
        log.habit = habit
    }

    // MARK: - Last missed day

    func testLastMissedScheduledDaySkipsOffDays() {
        // Mondays only; today is Monday 2026-01-12, the previous Monday is 1/5.
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2])

        XCTAssertEqual(
            habit.lastMissedScheduledDay(today: day(2026, 1, 12), calendar: calendar),
            DayKey(date: day(2026, 1, 5), calendar: calendar)
        )

        addLog(to: habit, on: day(2026, 1, 5))
        XCTAssertNil(habit.lastMissedScheduledDay(today: day(2026, 1, 12), calendar: calendar))
    }

    func testIsAtRiskMatchesLastMissedDay() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        for dayNumber in 6...10 {
            addLog(to: habit, on: day(2026, 1, dayNumber))
        }

        XCTAssertTrue(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))
        XCTAssertEqual(
            habit.lastMissedScheduledDay(today: day(2026, 1, 12), calendar: calendar),
            DayKey(date: day(2026, 1, 11), calendar: calendar)
        )

        addLog(to: habit, on: day(2026, 1, 11))
        XCTAssertFalse(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))
        XCTAssertNil(habit.lastMissedScheduledDay(today: day(2026, 1, 12), calendar: calendar))
    }

    func testRepairingMissedDayKeepsSingleLogAndRestoresStreak() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        for dayNumber in 6...10 {
            addLog(to: habit, on: day(2026, 1, dayNumber))
        }

        let missed = DayKey(date: day(2026, 1, 11), calendar: calendar)
        habit.toggle(on: missed, in: context)
        try? context.save()

        XCTAssertEqual(HabitLogService.logs(for: habit, on: missed).count, 1)
        XCTAssertFalse(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))
        XCTAssertEqual(habit.currentStreak(today: day(2026, 1, 12), calendar: calendar), 6)
    }

    // MARK: - Completion summary

    func testCompletionSummarySeparatesTodayFromMissedDays() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        for dayNumber in 9...11 {
            addLog(to: habit, on: day(2026, 1, dayNumber))
        }

        let summary = habit.completionSummary(
            lastDays: 4,
            endingOn: day(2026, 1, 12),
            calendar: calendar
        )

        XCTAssertEqual(summary.done, 3)
        XCTAssertEqual(summary.total, 4)
        XCTAssertEqual(summary.missed, 0)
        XCTAssertTrue(summary.isTodayPending)
        XCTAssertFalse(summary.isComplete)

        habit.toggle(on: DayKey(date: day(2026, 1, 12), calendar: calendar), in: context)
        try? context.save()

        let completed = habit.completionSummary(
            lastDays: 4,
            endingOn: day(2026, 1, 12),
            calendar: calendar
        )
        XCTAssertEqual(completed.done, 4)
        XCTAssertEqual(completed.missed, 0)
        XCTAssertFalse(completed.isTodayPending)
        XCTAssertTrue(completed.isComplete)
    }

    func testCompletionSummaryCountsPastMissesOnly() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        addLog(to: habit, on: day(2026, 1, 10))
        addLog(to: habit, on: day(2026, 1, 12))

        let summary = habit.completionSummary(
            lastDays: 3,
            endingOn: day(2026, 1, 12),
            calendar: calendar
        )

        XCTAssertEqual(summary.done, 2)
        XCTAssertEqual(summary.total, 3)
        XCTAssertEqual(summary.missed, 1)
        XCTAssertFalse(summary.isTodayPending)
    }

    func testCompletionSummaryExcludesOffDaysAndDaysBeforeCreation() {
        // Created Saturday 1/10; only Mondays count, and 1/12 is a Monday.
        let habit = makeHabit(createdAt: day(2026, 1, 10), weekdays: [2])

        let summary = habit.completionSummary(
            lastDays: 7,
            endingOn: day(2026, 1, 12),
            calendar: calendar
        )

        XCTAssertEqual(summary.done, 0)
        XCTAssertEqual(summary.total, 1)
        XCTAssertEqual(summary.missed, 0)
        XCTAssertTrue(summary.isTodayPending)
    }

    // MARK: - Next scheduled day

    func testNextScheduledDayFindsNextOccurrence() {
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2])

        XCTAssertEqual(
            [habit].nextScheduledDay(after: DayKey(date: day(2026, 1, 13), calendar: calendar)),
            DayKey(date: day(2026, 1, 19), calendar: calendar)
        )
        XCTAssertEqual(
            [habit].nextScheduledDay(after: DayKey(date: day(2026, 1, 12), calendar: calendar)),
            DayKey(date: day(2026, 1, 19), calendar: calendar)
        )
        XCTAssertNil([Habit]().nextScheduledDay(after: DayKey(date: day(2026, 1, 12), calendar: calendar)))
    }
}
