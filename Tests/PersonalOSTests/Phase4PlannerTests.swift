import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class Phase4PlannerTests: XCTestCase {

    private func makeDefaults(_ suffix: String) -> UserDefaults {
        let suite = "Phase4PlannerTests.\(suffix).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testScheduleAndUnscheduleTaskUpdatesMetaStore() {
        let defaults = makeDefaults("Schedule")
        let taskID = UUID()

        DailyPlannerEngine.scheduleTask(taskID, startMinute: 9 * 60 + 30, durationMinutes: 45, defaults: defaults)
        let loaded = TaskPlanMetaStore.load(for: taskID, defaults: defaults)
        XCTAssertEqual(loaded.reminderMinutes, 570)
        XCTAssertEqual(loaded.estimatedMinutes, 45)

        DailyPlannerEngine.unscheduleTask(taskID, defaults: defaults)
        let afterClear = TaskPlanMetaStore.load(for: taskID, defaults: defaults)
        XCTAssertNil(afterClear.reminderMinutes)
        XCTAssertEqual(afterClear.estimatedMinutes, 45)
    }

    func testDetectConflictsFindsOverlappingBlocks() {
        let blockA = PlannerTimeBlock(
            id: "a",
            entityID: UUID(),
            kind: .task,
            title: "مراجعة المشروع",
            subtitle: nil,
            startMinute: 9 * 60,
            durationMinutes: 60,
            isDone: false,
            isOverdue: false,
            icon: "checklist"
        )
        let blockB = PlannerTimeBlock(
            id: "b",
            entityID: UUID(),
            kind: .habit,
            title: "قراءة",
            subtitle: nil,
            startMinute: 9 * 60 + 30,
            durationMinutes: 45,
            isDone: false,
            isOverdue: false,
            icon: "book"
        )
        let blockC = PlannerTimeBlock(
            id: "c",
            entityID: UUID(),
            kind: .task,
            title: "مكالمة",
            subtitle: nil,
            startMinute: 11 * 60,
            durationMinutes: 30,
            isDone: false,
            isOverdue: false,
            icon: "phone"
        )

        let conflicts = DailyPlannerEngine.detectConflicts(in: [blockA, blockB, blockC])
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(conflicts.first?.overlapMinutes, 30)
        XCTAssertEqual(conflicts.first?.firstTitle, "مراجعة المشروع")
        XCTAssertEqual(conflicts.first?.secondTitle, "قراءة")
    }

    func testBuildDayPlanSeparatesScheduledAndUnscheduledAndComputesMinutes() throws {
        let defaults = makeDefaults("BuildDayPlan")
        let today = DayKey.today(calendar: .gregorian())
        let todayDate = today.date()

        let scheduledTask = DailyTask(title: "مهمة مجدولة", day: todayDate)
        scheduledTask.isDone = true
        let unscheduledTask = DailyTask(title: "مهمة بدون وقت", day: todayDate)
        DailyPlannerEngine.scheduleTask(scheduledTask.id, startMinute: 10 * 60, durationMinutes: 60, defaults: defaults)

        let habit = Habit(name: "رياضة")
        habit.createdDayKey = today.rawValue
        habit.reminderMinutes = 7 * 60

        let plan = DailyPlannerEngine.buildDayPlan(
            for: today,
            tasks: [scheduledTask, unscheduledTask],
            habits: [habit],
            defaults: defaults
        )

        XCTAssertEqual(plan.blocks.count, 2)
        XCTAssertEqual(plan.unscheduled.count, 1)
        XCTAssertEqual(plan.unscheduled.first?.title, "مهمة بدون وقت")
        XCTAssertEqual(plan.plannedMinutes, 90)
        XCTAssertEqual(plan.completedMinutes, 60)
        XCTAssertTrue(plan.conflicts.isEmpty)
    }

    func testBuildMonthCalendarAggregatesMultiDomainIndicators() {
        let defaults = makeDefaults("MonthCalendar")
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let todayDate = today.date(in: cal.timeZone)

        let task = DailyTask(title: "اختبار", day: todayDate)
        task.isDone = true
        let obligation = FinanceObligation(title: "فاتورة", amount: 100, dueDate: todayDate)
        let sleep = SleepLog(
            dayKey: today.rawValue,
            bedtime: todayDate.addingTimeInterval(-8 * 3600),
            wakeTime: todayDate,
            durationMinutes: 480
        )

        let summaries = DailyPlannerEngine.buildMonthCalendar(
            for: todayDate,
            tasks: [task],
            habits: [],
            obligations: [obligation],
            sleepLogs: [sleep],
            defaults: defaults,
            calendar: cal
        )

        let todaySummary = summaries.first { $0.dayKey == today }
        XCTAssertNotNil(todaySummary)
        XCTAssertEqual(todaySummary?.tasksTotal, 1)
        XCTAssertEqual(todaySummary?.tasksDone, 1)
        XCTAssertEqual(todaySummary?.obligationsDue, 1)
        XCTAssertEqual(todaySummary?.obligationsPaid, 0)
        XCTAssertEqual(todaySummary?.sleepMinutes, 480)
        XCTAssertEqual(todaySummary?.hasAnyActivity, true)
    }

    func testFormattedDurationFormatsHoursAndMinutes() {
        XCTAssertEqual(DailyPlannerEngine.formattedDuration(30), "30 د")
        XCTAssertEqual(DailyPlannerEngine.formattedDuration(60), "1 س")
        XCTAssertEqual(DailyPlannerEngine.formattedDuration(95), "1 س 35 د")
    }
}
