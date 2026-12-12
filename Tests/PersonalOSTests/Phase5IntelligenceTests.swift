import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class Phase5IntelligenceTests: XCTestCase {

    private var containers: [ModelContainer] = []

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeDefaults(_ suffix: String) -> UserDefaults {
        let suite = "Phase5IntelligenceTests.\(suffix).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeInMemoryContext() throws -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return container.mainContext
    }

    func testSubtasksAddToggleDeleteAndProgress() {
        let defaults = makeDefaults("Subtasks")
        let taskID = UUID()

        TaskIntelligenceEngine.addSubtask(title: "خطوة ١", to: taskID, defaults: defaults)
        let afterSecond = TaskIntelligenceEngine.addSubtask(title: "خطوة ٢", to: taskID, defaults: defaults)
        XCTAssertEqual(afterSecond.subtasks.count, 2)
        XCTAssertEqual(afterSecond.subtaskDoneCount, 0)

        let firstID = afterSecond.subtasks[0].id
        let toggled = TaskIntelligenceEngine.toggleSubtask(firstID, for: taskID, defaults: defaults)
        XCTAssertEqual(toggled.subtaskDoneCount, 1)
        XCTAssertEqual(toggled.subtaskFraction, 0.5, accuracy: 0.001)

        let afterDelete = TaskIntelligenceEngine.deleteSubtask(firstID, for: taskID, defaults: defaults)
        XCTAssertEqual(afterDelete.subtasks.count, 1)
        XCTAssertEqual(afterDelete.subtaskDoneCount, 0)
    }

    func testTaskDependenciesDetectCyclesAndBlockingTasks() throws {
        let defaults = makeDefaults("Dependencies")
        let taskA = DailyTask(title: "تصميم")
        let taskB = DailyTask(title: "تطوير")
        let taskC = DailyTask(title: "نشر")

        // B depends on A, C depends on B
        TaskIntelligencePersistence.save(TaskIntelligenceMeta(blockedByTaskIDs: [taskA.id]), for: taskB.id, defaults: defaults)
        TaskIntelligencePersistence.save(TaskIntelligenceMeta(blockedByTaskIDs: [taskB.id]), for: taskC.id, defaults: defaults)

        XCTAssertTrue(TaskIntelligenceEngine.wouldCreateCycle(taskID: taskA.id, addingDependency: taskC.id, defaults: defaults))
        XCTAssertFalse(TaskIntelligenceEngine.wouldCreateCycle(taskID: taskC.id, addingDependency: taskA.id, defaults: defaults))

        XCTAssertTrue(TaskIntelligenceEngine.isBlocked(taskB.id, in: [taskA, taskB, taskC], defaults: defaults))
        taskA.isDone = true
        XCTAssertFalse(TaskIntelligenceEngine.isBlocked(taskB.id, in: [taskA, taskB, taskC], defaults: defaults))
    }

    func testRecurringTaskSpawnsNextOccurrenceOnceOnCompletion() throws {
        let defaults = makeDefaults("Recurring")
        let context = try makeInMemoryContext()
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal).date(in: cal.timeZone)

        let task = DailyTask(title: "مراجعة أسبوعية", day: today)
        context.insert(task)

        let meta = TaskIntelligenceMeta(
            subtasks: [TaskSubtask(title: "فحص البريد", isDone: true)],
            recurrence: TaskRecurrenceRule(frequency: .weekly, interval: 1)
        )
        TaskIntelligencePersistence.save(meta, for: task.id, defaults: defaults)

        let outcome = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        XCTAssertTrue(outcome.isCompleted)

        let allTasks = try context.fetch(FetchDescriptor<DailyTask>())
        XCTAssertEqual(allTasks.count, 2)
        let spawned = try XCTUnwrap(allTasks.first { $0.id != task.id })
        let spawnedMeta = TaskIntelligencePersistence.load(for: spawned.id, defaults: defaults)
        XCTAssertEqual(spawnedMeta.recurrence.frequency, .weekly)
        XCTAssertEqual(spawnedMeta.subtasks.count, 1)
        XCTAssertFalse(spawnedMeta.subtasks[0].isDone)

        // Toggle off and back on must not spawn a duplicate for the same day
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)
        let afterRetoggle = try context.fetch(FetchDescriptor<DailyTask>())
        XCTAssertEqual(afterRetoggle.count, 2)
    }

    func testWeightedGoalProgressAndCompletionForecast() throws {
        let defaults = makeDefaults("GoalIntel")
        let cal = Calendar.gregorian()
        let now = Date.now
        let createdTenDaysAgo = cal.date(byAdding: .day, value: -9, to: now) ?? now
        let targetInTwentyDays = cal.date(byAdding: .day, value: 20, to: now) ?? now

        let goal = Goal(title: "إتقان Swift", targetDate: targetInTwentyDays, createdAt: createdTenDaysAgo)
        let task1 = DailyTask(title: "درس ١")
        task1.isDone = true
        let task2 = DailyTask(title: "درس ٢")
        let link1 = GoalTaskLink(goalID: goal.id, taskID: task1.id)
        let link2 = GoalTaskLink(goalID: goal.id, taskID: task2.id)

        let ext = GoalExtendedData(
            target: GoalMeasurableTarget(targetValue: 10, currentValue: 5, unit: "دروس"),
            milestones: [
                GoalMilestone(title: "الأساسيات", isCompleted: true),
                GoalMilestone(title: "التطبيق", isCompleted: false)
            ]
        )

        let weighted = GoalIntelligenceEngine.weightedFraction(
            for: goal,
            tasks: [task1, task2],
            links: [link1, link2],
            habits: [],
            extended: ext,
            weights: .default,
            defaults: defaults
        )
        XCTAssertEqual(weighted, 0.5, accuracy: 0.001)

        let forecast = GoalIntelligenceEngine.forecast(
            for: goal,
            tasks: [task1, task2],
            links: [link1, link2],
            habits: [],
            extended: ext,
            weights: .default,
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(forecast.paceStatus, .onTrack)
        XCTAssertNotNil(forecast.estimatedCompletionDate)
        XCTAssertEqual(forecast.estimatedDaysRemaining, 10)
    }
}
