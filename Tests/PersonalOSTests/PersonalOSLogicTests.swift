import XCTest
import SwiftData
@testable import PersonalOS

/// Phase 02 characterization tests for the current logic.
///
/// These tests deliberately use explicit calendars and dates where the API
/// allows it. They document current behavior, including behavior that Phase 03
/// will replace (for example: the current schedule is applied to history).
@MainActor
final class PersonalOSLogicTests: XCTestCase {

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
        _ name: String = "عادة",
        createdAt: Date,
        weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    ) -> Habit {
        let habit = Habit(name: name, targetWeekdays: weekdays, createdAt: createdAt)
        habit.createdDayKey = DayKey(date: createdAt, calendar: calendar).rawValue
        context.insert(habit)
        return habit
    }

    private func addLog(to habit: Habit, on date: Date) {
        let day = DayKey(date: date, calendar: calendar)
        let log = HabitLog(dayKey: day, timeZone: calendar.timeZone)
        context.insert(log)
        log.habit = habit
    }

    // MARK: - Existence and schedule

    func testExistedUsesCreationDay() {
        let habit = makeHabit(createdAt: day(2026, 1, 10))

        XCTAssertFalse(habit.existed(on: day(2026, 1, 9), calendar: calendar))
        XCTAssertTrue(habit.existed(on: day(2026, 1, 10), calendar: calendar))
        XCTAssertTrue(habit.existed(on: day(2026, 1, 11), calendar: calendar))
    }

    func testScheduleUsesCalendarWeekdayNumbers() {
        // 2026-01-05 is a Monday (Calendar weekday 2).
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2])

        XCTAssertTrue(habit.isScheduled(on: day(2026, 1, 5), calendar: calendar))
        XCTAssertFalse(habit.isScheduled(on: day(2026, 1, 6), calendar: calendar))
        XCTAssertTrue(habit.isScheduled(on: day(2026, 1, 12), calendar: calendar))
    }

    func testEmptyScheduleMeansEveryDay() {
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [])

        for offset in 0..<7 {
            let date = calendar.date(byAdding: .day, value: offset, to: day(2026, 1, 5))!
            XCTAssertTrue(habit.isScheduled(on: date, calendar: calendar))
        }
    }

    func testScheduleDescription() {
        let everyDay = makeHabit(createdAt: day(2026, 1, 1), weekdays: [1, 2, 3, 4, 5, 6, 7])
        let selected = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2, 4])

        XCTAssertEqual(everyDay.scheduleDescription, "كل يوم")
        XCTAssertNotEqual(selected.scheduleDescription, "كل يوم")
        XCTAssertFalse(selected.scheduleDescription.isEmpty)
    }

    // MARK: - Completion and streaks

    func testToggleCreatesAndRemovesOneLog() {
        let habit = Habit(name: "قراءة")
        context.insert(habit)

        let today = Date.now
        habit.toggle(on: today, in: context)
        try? context.save()
        XCTAssertEqual(habit.logs.count, 1)
        XCTAssertTrue(habit.isCompleted(on: today))

        habit.toggle(on: today, in: context)
        try? context.save()
        XCTAssertEqual(habit.logs.count, 0)
        XCTAssertFalse(habit.isCompleted(on: today))
    }

    func testToggleRemovesPreexistingDuplicateLogs() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        let date = day(2026, 1, 12)
        addLog(to: habit, on: date)
        addLog(to: habit, on: date)
        XCTAssertEqual(habit.logs.count, 2)

        habit.toggle(on: date, in: context, calendar: calendar)
        try? context.save()
        XCTAssertEqual(habit.logs.count, 0)

        habit.toggle(on: date, in: context, calendar: calendar)
        try? context.save()
        XCTAssertEqual(habit.logs.count, 1)
    }

    func testCurrentStreakSkipsOffDays() {
        // Monday-only habit: 2026-01-05 and 2026-01-12 are both Mondays.
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2])
        addLog(to: habit, on: day(2026, 1, 5))
        addLog(to: habit, on: day(2026, 1, 12))

        XCTAssertEqual(habit.currentStreak(today: day(2026, 1, 12), calendar: calendar), 2)
    }

    func testCurrentStreakAllowsTodayToBePending() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        addLog(to: habit, on: day(2026, 1, 10))
        addLog(to: habit, on: day(2026, 1, 11))

        XCTAssertEqual(habit.currentStreak(today: day(2026, 1, 12), calendar: calendar), 2)
    }

    func testCurrentStreakBreaksOnMissedScheduledDay() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        addLog(to: habit, on: day(2026, 1, 10))

        XCTAssertEqual(habit.currentStreak(today: day(2026, 1, 12), calendar: calendar), 0)
    }

    func testBestStreakIsAtLeastCurrentStreak() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        for dayNumber in 8...11 {
            addLog(to: habit, on: day(2026, 1, dayNumber))
        }

        let current = habit.currentStreak(today: day(2026, 1, 12), calendar: calendar)
        let best = habit.bestStreak(today: day(2026, 1, 12), calendar: calendar)
        XCTAssertEqual(current, 4)
        XCTAssertGreaterThanOrEqual(best, current)
    }

    func testCompletionCountsOnlyScheduledDaysWithinWindow() {
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2])
        addLog(to: habit, on: day(2026, 1, 5))
        addLog(to: habit, on: day(2026, 1, 12))

        let week = habit.completion(lastDays: 7, endingOn: day(2026, 1, 12), calendar: calendar)
        XCTAssertEqual(week.done, 1)
        XCTAssertEqual(week.total, 1)

        let eightDays = habit.completion(lastDays: 8, endingOn: day(2026, 1, 12), calendar: calendar)
        XCTAssertEqual(eightDays.done, 2)
        XCTAssertEqual(eightDays.total, 2)
    }

    func testCompletionExcludesDaysBeforeCreation() {
        let habit = makeHabit(createdAt: day(2026, 1, 10))
        let progress = habit.completion(lastDays: 7, endingOn: day(2026, 1, 12), calendar: calendar)

        XCTAssertEqual(progress.total, 3) // Jan 10, 11, 12
        XCTAssertEqual(progress.done, 0)
    }

    func testIsAtRiskWhenPreviousScheduledDayWasMissed() {
        let habit = makeHabit(createdAt: day(2026, 1, 1))
        addLog(to: habit, on: day(2026, 1, 10))

        XCTAssertTrue(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))

        addLog(to: habit, on: day(2026, 1, 11))
        XCTAssertFalse(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))

        addLog(to: habit, on: day(2026, 1, 12))
        XCTAssertFalse(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))
    }

    func testIsAtRiskIgnoresOffDays() {
        // Monday-only habit. The previous scheduled day is Monday Jan 5.
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2])
        XCTAssertTrue(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))

        addLog(to: habit, on: day(2026, 1, 5))
        XCTAssertFalse(habit.isAtRisk(today: day(2026, 1, 12), calendar: calendar))
    }

    func testDailyProgressUsesOnlyScheduledExistingHabits() {
        let today = day(2026, 1, 12)
        let scheduled = makeHabit("مجدولة", createdAt: day(2026, 1, 1), weekdays: [2])
        let off = makeHabit("غير مجدولة", createdAt: day(2026, 1, 1), weekdays: [3])

        let before = [scheduled, off].dailyProgress(on: today, calendar: calendar)
        XCTAssertEqual(before.total, 1)
        XCTAssertEqual(before.done, 0)

        addLog(to: scheduled, on: today)
        let after = [scheduled, off].dailyProgress(on: today, calendar: calendar)
        XCTAssertEqual(after.total, 1)
        XCTAssertEqual(after.done, 1)
        XCTAssertTrue(after.isComplete)
    }

    /// Phase 03: تغيير الجدول لا يعيد كتابة الماضي.
    func testScheduleChangePreservesHistory() {
        let habit = makeHabit(createdAt: day(2026, 1, 1), weekdays: [2]) // Monday
        habit.seedInitialSchedulePeriod(in: context)

        let monday = DayKey(year: 2026, month: 1, day: 5)
        let tuesday = DayKey(year: 2026, month: 1, day: 6)

        XCTAssertTrue(habit.isScheduled(on: monday))
        XCTAssertFalse(habit.isScheduled(on: tuesday))

        habit.updateSchedule(to: [3], on: tuesday, in: context) // Tuesday

        // الماضي (الاثنين) يبقى على جدول الاثنين القديم.
        XCTAssertTrue(habit.isScheduled(on: monday))
        // الجدول الجديد يسري من يوم التعديل نفسه.
        XCTAssertTrue(habit.isScheduled(on: tuesday))
        XCTAssertTrue(habit.isScheduled(on: DayKey(year: 2026, month: 1, day: 13)))
    }

    func testMinimumTextFallsBackToName() {
        let habit = Habit(name: "قراءة", minimumVersion: "")
        XCTAssertEqual(habit.minimumText, "قراءة")

        habit.minimumVersion = "صفحة واحدة"
        XCTAssertEqual(habit.minimumText, "صفحة واحدة")
    }

    // MARK: - Tasks

    func testTaskDueOverdueAndUpcoming() {
        let task = DailyTask(title: "مهمة", day: day(2026, 1, 10))
        task.day = calendar.startOfDay(for: day(2026, 1, 10))

        let today = day(2026, 1, 12)
        XCTAssertFalse(task.isDue(on: today, calendar: calendar))
        XCTAssertTrue(task.isOverdue(asOf: today, calendar: calendar))
        XCTAssertFalse(task.isUpcoming(asOf: today, calendar: calendar))

        let future = DailyTask(title: "قادمة", day: day(2026, 1, 13))
        future.day = calendar.startOfDay(for: day(2026, 1, 13))
        XCTAssertTrue(future.isUpcoming(asOf: today, calendar: calendar))
    }

    func testTaskCarryOverAndToggle() {
        let task = DailyTask(title: "مهمة", day: day(2026, 1, 10))
        task.day = calendar.startOfDay(for: day(2026, 1, 10))

        task.carryOver(to: day(2026, 1, 12), calendar: calendar)
        XCTAssertEqual(task.day, calendar.startOfDay(for: day(2026, 1, 12)))
        XCTAssertTrue(task.isDue(on: day(2026, 1, 12), calendar: calendar))

        task.toggle()
        XCTAssertTrue(task.isDone)
        XCTAssertNotNil(task.completedAt)

        task.toggle()
        XCTAssertFalse(task.isDone)
        XCTAssertNil(task.completedAt)
    }

    func testTaskProgressAndOverdueCount() {
        let today = day(2026, 1, 12)
        let done = DailyTask(title: "منجزة", day: today)
        done.day = calendar.startOfDay(for: today)
        done.isDone = true

        let pending = DailyTask(title: "معلقة", day: today)
        pending.day = calendar.startOfDay(for: today)

        let overdue = DailyTask(title: "متأخرة", day: day(2026, 1, 10))
        overdue.day = calendar.startOfDay(for: day(2026, 1, 10))

        let tasks = [done, pending, overdue]
        let progress = tasks.progress(on: today)
        XCTAssertEqual(progress.total, 2)
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(tasks.overdueCount(asOf: today), 1)
    }

    // MARK: - Groups

    func testGroupBucketingPlacesUngroupedLast() {
        let group = ItemGroup(name: "صباحي")
        context.insert(group)

        let first = Habit(name: "أ", groupID: group.id)
        let second = Habit(name: "ب", groupID: nil)
        let third = Habit(name: "ج", groupID: UUID())

        let buckets = GroupBucketing.buckets([first, second, third], groups: [group]) { $0.groupID }
        XCTAssertEqual(buckets.count, 2)
        XCTAssertEqual(buckets[0].group?.id, group.id)
        XCTAssertEqual(buckets[0].items.count, 1)
        XCTAssertNil(buckets[1].group)
        XCTAssertEqual(buckets[1].items.count, 2)
    }

    // MARK: - Undo snapshots

    func testDeletedHabitSnapshotRestoresLogs() {
        let habit = Habit(name: "قراءة", targetWeekdays: [2, 4], identity: "أنا قارئ")
        context.insert(habit)

        let first = Calendar.current.startOfDay(for: .now)
        let second = Calendar.current.date(byAdding: .day, value: -1, to: first)!
        let log1 = HabitLog(date: first)
        let log2 = HabitLog(date: second)
        context.insert(log1)
        context.insert(log2)
        log1.habit = habit
        log2.habit = habit

        let snapshot = DeletedHabitSnapshot(habit)
        context.delete(habit)

        let restored = snapshot.restore(in: context)
        XCTAssertEqual(restored.name, "قراءة")
        XCTAssertEqual(restored.targetWeekdays, [2, 4])
        XCTAssertEqual(restored.identity, "أنا قارئ")
        XCTAssertEqual(restored.logs.count, 2)
    }

    func testDeletedTaskSnapshotRestoresState() {
        let task = DailyTask(title: "مهمة", day: .now)
        task.isDone = true
        task.completedAt = .now
        context.insert(task)

        let snapshot = DeletedTaskSnapshot(task)
        context.delete(task)

        let restored = snapshot.restore(in: context)
        XCTAssertEqual(restored.title, "مهمة")
        XCTAssertTrue(restored.isDone)
        XCTAssertNotNil(restored.completedAt)
    }

    // MARK: - Formatting and weekdays

    func testReminderMinutesRoundTrip() {
        let date = calendar.date(from: DateComponents(
            year: 2026, month: 1, day: 12, hour: 8, minute: 30
        ))!
        XCTAssertEqual(HabitReminder.minutes(from: date, calendar: calendar), 8 * 60 + 30)
    }

    func testWeekdayOrderHonorsFirstWeekday() {
        var sundayFirst = calendar!
        sundayFirst.firstWeekday = 1
        XCTAssertEqual(Weekday.ordered(calendar: sundayFirst), [1, 2, 3, 4, 5, 6, 7])

        var mondayFirst = calendar!
        mondayFirst.firstWeekday = 2
        XCTAssertEqual(Weekday.ordered(calendar: mondayFirst), [2, 3, 4, 5, 6, 7, 1])
    }

    func testArabicCounts() {
        XCTAssertEqual(ArabicCount.habits(1), "عادة واحدة")
        XCTAssertEqual(ArabicCount.habits(2), "عادتان")
        XCTAssertEqual(ArabicCount.habits(3), "3 عادات")
        XCTAssertEqual(ArabicCount.habits(11), "11 عادة")
        XCTAssertEqual(ArabicCount.tasks(2), "مهمتان")
        XCTAssertEqual(ArabicCount.streakDays(2), "يومان")
    }

    // MARK: - Widget snapshot

    func testWidgetSnapshotCodableRoundTrip() throws {
        let data = try JSONEncoder().encode(WidgetSnapshot.sample)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: data)

        XCTAssertEqual(decoded.habitsDone, 2)
        XCTAssertEqual(decoded.habitsTotal, 4)
        XCTAssertEqual(decoded.tasksDone, 1)
        XCTAssertEqual(decoded.tasksTotal, 3)
        XCTAssertEqual(decoded.done, 3)
        XCTAssertEqual(decoded.total, 7)
        XCTAssertEqual(decoded.habits.count, 4)
        XCTAssertTrue(decoded.isFromToday)
    }

    func testWidgetSnapshotEmptyHasZeroFraction() {
        XCTAssertEqual(WidgetSnapshot.empty.fraction, 0)
        XCTAssertEqual(WidgetSnapshot.empty.done, 0)
        XCTAssertEqual(WidgetSnapshot.empty.total, 0)
    }

    // MARK: - Report

    func testReportTodayAndLast7AreConsistent() {
        let habit = Habit(name: "قراءة", createdAt: Calendar.current.date(byAdding: .day, value: -1, to: .now)!)
        context.insert(habit)

        let log = HabitLog(date: .now)
        context.insert(log)
        log.habit = habit

        let report = [habit].report()
        XCTAssertEqual(report.today.done, 1)
        XCTAssertEqual(report.today.total, 1)
        XCTAssertEqual(report.last7.total, 2)
        XCTAssertEqual(report.last7.done, 1)
        XCTAssertEqual(report.totalHabits, 1)
        XCTAssertFalse(report.insights.isEmpty)
    }

    func testActivitySquaresProducesTwelveWeeks() {
        let habit = Habit(name: "قراءة", createdAt: Calendar.current.date(byAdding: .day, value: -90, to: .now)!)
        context.insert(habit)

        let squares = [habit].activitySquares(weeks: 12)
        XCTAssertEqual(squares.count, 84)

        let todaySquare = squares.first {
            Calendar.current.isDate($0.date, inSameDayAs: .now)
        }
        XCTAssertNotNil(todaySquare?.intensity)
    }

    // MARK: - CSV export

    func testCSVExportContainsHeaderAndHabitName() {
        let habit = Habit(name: "قراءة", createdAt: .now)
        context.insert(habit)

        let data = ReportExporter.csvData(habits: [habit], groups: [])
        let text = String(decoding: data, as: UTF8.self)

        XCTAssertTrue(text.contains("العادة"))
        XCTAssertTrue(text.contains("قراءة"))
        XCTAssertTrue(text.contains("التاريخ"))
    }
}
