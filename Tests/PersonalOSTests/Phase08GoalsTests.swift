import XCTest
import SwiftData
@testable import PersonalOS

/// اختبارات Phase 08: الأهداف، ربط المهام، التقدّم المشتق، والحذف والترحيل.
@MainActor
final class Phase08GoalsTests: XCTestCase {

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

    // MARK: - Helpers

    private func links() throws -> [GoalTaskLink] {
        try context.fetch(FetchDescriptor<GoalTaskLink>())
    }

    private func tasks() throws -> [DailyTask] {
        try context.fetch(FetchDescriptor<DailyTask>())
    }

    // MARK: - Goal basics

    func testNewGoalDefaultsToActive() throws {
        let goal = Goal(title: "إتقان التصميم", details: "أساسيات قبل نهاية الشهر")
        context.insert(goal)
        try context.save()

        XCTAssertEqual(goal.status, .active)
        XCTAssertFalse(goal.isCompleted)
        XCTAssertNil(goal.completedAt)
        XCTAssertTrue(goal.details == "أساسيات قبل نهاية الشهر")
    }

    func testTargetOverdueAndDaysRemaining() {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let inThreeDays = calendar.date(byAdding: .day, value: 3, to: today)!

        let overdueGoal = Goal(title: "متأخر", targetDate: yesterday)
        XCTAssertTrue(overdueGoal.isTargetOverdue(asOf: today, calendar: calendar))
        XCTAssertEqual(overdueGoal.daysUntilTarget(asOf: today, calendar: calendar), -1)

        let futureGoal = Goal(title: "قادم", targetDate: inThreeDays)
        XCTAssertFalse(futureGoal.isTargetOverdue(asOf: today, calendar: calendar))
        XCTAssertEqual(futureGoal.daysUntilTarget(asOf: today, calendar: calendar), 3)

        futureGoal.status = .completed
        XCTAssertFalse(futureGoal.isTargetOverdue(asOf: today, calendar: calendar))
    }

    // MARK: - Linking

    func testSettingGoalReplacesPreviousLinkWithoutDuplicates() throws {
        let firstGoal = Goal(title: "الهدف الأول")
        let secondGoal = Goal(title: "الهدف الثاني")
        let task = DailyTask(title: "مهمة")
        context.insert(firstGoal)
        context.insert(secondGoal)
        context.insert(task)
        try context.save()

        GoalLinkService.setGoal(firstGoal.id, for: task, in: context, links: try links())
        try context.save()

        XCTAssertEqual(GoalLinkService.goalID(for: task, in: try links()), firstGoal.id)

        // إعادة الربط بالهدف الثاني يجب أن تزيل الرابط الأول ولا تكرره.
        GoalLinkService.setGoal(secondGoal.id, for: task, in: context, links: try links())
        try context.save()

        let stored = try links()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.goalID, secondGoal.id)
        XCTAssertEqual(GoalLinkService.goal(for: task, goals: [firstGoal, secondGoal], links: stored)?.id, secondGoal.id)

        // إزالة الهدف تجعل المهمة بلا هدف.
        GoalLinkService.setGoal(nil, for: task, in: context, links: stored)
        try context.save()
        XCTAssertTrue(try links().isEmpty)
        XCTAssertNil(GoalLinkService.goalID(for: task, in: try links()))
    }

    func testUnlinkedTasksRemainValid() throws {
        let task = DailyTask(title: "مهمة بلا هدف")
        context.insert(task)
        try context.save()

        XCTAssertNil(GoalLinkService.goal(for: task, goals: [], links: try links()))
        XCTAssertEqual(try tasks().count, 1)
        XCTAssertFalse(task.isDone)
    }

    // MARK: - Derived progress

    func testProgressIsDerivedFromLinkedTasksOnly() throws {
        let goal = Goal(title: "هدف")
        let doneTask = DailyTask(title: "منجزة")
        let openTask = DailyTask(title: "مفتوحة")
        let unrelated = DailyTask(title: "غير مرتبطة")
        context.insert(goal)
        context.insert(doneTask)
        context.insert(openTask)
        context.insert(unrelated)
        context.insert(GoalTaskLink(goalID: goal.id, taskID: doneTask.id))
        context.insert(GoalTaskLink(goalID: goal.id, taskID: openTask.id))
        doneTask.toggle()
        try context.save()

        let storedTasks = try tasks()
        let storedLinks = try links()
        let linked = GoalLinkService.linkedTasks(for: goal, tasks: storedTasks, links: storedLinks)
        XCTAssertEqual(linked.count, 2)

        let progress = goal.progress(tasks: storedTasks, links: storedLinks)
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(progress.total, 2)
        XCTAssertEqual(progress.fraction, 0.5, accuracy: 0.0001)
        XCTAssertFalse(progress.isComplete)

        // إنجاز المهمة الثانية يحدّث التقدّم دون تخزين قيمة يدوية.
        openTask.toggle()
        try context.save()

        let updated = goal.progress(tasks: try tasks(), links: try links())
        XCTAssertEqual(updated.done, 2)
        XCTAssertTrue(updated.isComplete)
        XCTAssertEqual(updated.fraction, 1)
    }

    func testGoalWithNoTasksHasZeroProgress() throws {
        let goal = Goal(title: "هدف جديد")
        context.insert(goal)
        try context.save()

        let progress = goal.progress(tasks: try tasks(), links: try links())
        XCTAssertEqual(progress.done, 0)
        XCTAssertEqual(progress.total, 0)
        XCTAssertFalse(progress.isComplete)
        XCTAssertEqual(progress.fraction, 0)
    }

    // MARK: - Deletion

    func testDeletingGoalRemovesLinksButKeepsTasks() throws {
        let goal = Goal(title: "هدف")
        let task = DailyTask(title: "مهمة")
        context.insert(goal)
        context.insert(task)
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))
        try context.save()

        GoalLinkService.removeLinks(forGoalID: goal.id, from: try links(), in: context)
        context.delete(goal)
        try context.save()

        XCTAssertTrue(try links().isEmpty)
        XCTAssertEqual(try tasks().count, 1)
        XCTAssertEqual(try tasks().first?.title, "مهمة")
    }

    func testDeletedTaskSnapshotRestoresGoalLink() throws {
        let goal = Goal(title: "هدف")
        let task = DailyTask(title: "مهمة", day: Date(timeIntervalSince1970: 1_790_000_000))
        context.insert(goal)
        context.insert(task)
        context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))
        task.toggle()
        try context.save()

        let taskDay = task.day
        let goalID = GoalLinkService.goalID(for: task, in: try links())
        let snapshot = DeletedTaskSnapshot(task, goalID: goalID)

        GoalLinkService.removeLinks(forTaskID: task.id, from: try links(), in: context)
        context.delete(task)
        try context.save()
        XCTAssertTrue(try links().isEmpty)
        XCTAssertTrue(try tasks().isEmpty)

        let restored = snapshot.restore(in: context)
        if let goalID = snapshot.goalID {
            context.insert(GoalTaskLink(goalID: goalID, taskID: restored.id))
        }
        try context.save()

        XCTAssertEqual(try tasks().count, 1)
        XCTAssertEqual(restored.isDone, true)
        XCTAssertEqual(restored.day, Calendar.current.startOfDay(for: taskDay))
        XCTAssertEqual(try links().first?.goalID, goal.id)
        XCTAssertEqual(try links().first?.taskID, restored.id)
    }

    func testPruneOrphansRemovesDanglingLinks() throws {
        let goal = Goal(title: "هدف")
        let task = DailyTask(title: "مهمة")
        context.insert(goal)
        context.insert(task)
        let valid = GoalTaskLink(goalID: goal.id, taskID: task.id)
        let orphanGoal = GoalTaskLink(goalID: UUID(), taskID: task.id)
        let orphanTask = GoalTaskLink(goalID: goal.id, taskID: UUID())
        context.insert(valid)
        context.insert(orphanGoal)
        context.insert(orphanTask)
        try context.save()

        let removed = GoalLinkService.pruneOrphans(
            goals: [goal],
            tasks: [task],
            links: try links(),
            in: context
        )
        try context.save()

        XCTAssertEqual(removed, 2)
        XCTAssertEqual(try links().count, 1)
        XCTAssertEqual(try links().first?.id, valid.id)
    }

    // MARK: - Migration

    func testV2StoreMigratesToV3PreservingTasks() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pos-goal-migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = directory.appendingPathComponent("store.sqlite")
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_780_000_000))

        // 1) مخزن V2 حقيقي يحتوي مهمة منجزة ومهمة مفتوحة.
        let v2Schema = Schema(versionedSchema: AppSchemaV2.self)
        let v2Configuration = ModelConfiguration(schema: v2Schema, url: url, cloudKitDatabase: .none)
        let v2Container = try ModelContainer(
            for: v2Schema,
            migrationPlan: nil,
            configurations: [v2Configuration]
        )
        let v2Context = ModelContext(v2Container)
        let doneTask = DailyTask(title: "منجزة", day: day)
        doneTask.isDone = true
        doneTask.completedAt = day
        let openTask = DailyTask(title: "مفتوحة", day: day)
        v2Context.insert(doneTask)
        v2Context.insert(openTask)
        try v2Context.save()

        // 2) فتح المخزن نفسه بـ V3 مع خطة الهجرة.
        let v3Schema = Schema(versionedSchema: AppSchemaV4.self)
        let v3Configuration = ModelConfiguration(schema: v3Schema, url: url, cloudKitDatabase: .none)
        let v3Container = try ModelContainer(
            for: v3Schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: [v3Configuration]
        )
        let v3Context = ModelContext(v3Container)

        let migratedTasks = try v3Context.fetch(
            FetchDescriptor<DailyTask>(sortBy: [SortDescriptor(\.createdAt)])
        )
        XCTAssertEqual(migratedTasks.count, 2, "يجب ألا تُفقد مهام V2")
        XCTAssertEqual(migratedTasks.filter(\.isDone).count, 1)
        XCTAssertEqual(migratedTasks.first { $0.title == "منجزة" }?.completedAt, day)
        XCTAssertEqual(migratedTasks.first { $0.title == "مفتوحة" }?.day, day)

        // 3) النموذجان الجديدان يعملان بعد الترحيل.
        let goal = Goal(title: "هدف بعد الترحيل")
        v3Context.insert(goal)
        v3Context.insert(GoalTaskLink(goalID: goal.id, taskID: doneTask.id))
        try v3Context.save()

        let migratedGoals = try v3Context.fetch(FetchDescriptor<Goal>())
        let migratedLinks = try v3Context.fetch(FetchDescriptor<GoalTaskLink>())
        XCTAssertEqual(migratedGoals.count, 1)
        XCTAssertEqual(migratedLinks.count, 1)
        XCTAssertEqual(migratedLinks.first?.goalID, goal.id)
    }

    // MARK: - Goal Picker UX Safeguard

    func testGoalAssignmentAppliesImmediatelyWhenUnlinked() {
        let goalA = UUID()
        var assignment = TaskGoalAssignment(originalGoalID: nil)

        let outcome = assignment.select(goalA)
        XCTAssertEqual(outcome, .applied(goalA))
        XCTAssertEqual(assignment.selectedGoalID, goalA)
        XCTAssertFalse(assignment.needsConfirmation)
        XCTAssertTrue(assignment.hasChanges)
    }

    func testGoalAssignmentRequiresConfirmationWhenSwitchingGoalsAndPreservesOnCancel() {
        let goalA = UUID()
        let goalB = UUID()
        var assignment = TaskGoalAssignment(originalGoalID: goalA)

        // اختيار الهدف نفسه لا يغيّر شيئاً ولا يطلب تأكيداً.
        XCTAssertEqual(assignment.select(goalA), .unchanged)
        XCTAssertFalse(assignment.needsConfirmation)

        // اختيار هدف جديد لمهمة مرتبطة يطلب تأكيد النقل ويُبقي الارتباط القديم معلقاً.
        let outcome = assignment.select(goalB)
        XCTAssertEqual(outcome, .confirmationRequired(from: goalA, to: goalB))
        XCTAssertTrue(assignment.needsConfirmation)
        XCTAssertEqual(assignment.selectedGoalID, goalA)
        XCTAssertEqual(assignment.proposedGoalID, goalB)
        XCTAssertFalse(assignment.hasChanges)

        // عند الإلغاء، يبقى الارتباط القديم كما هو.
        assignment.cancelTransfer()
        XCTAssertFalse(assignment.needsConfirmation)
        XCTAssertEqual(assignment.selectedGoalID, goalA)
        XCTAssertNil(assignment.proposedGoalID)
        XCTAssertFalse(assignment.hasChanges)
    }

    func testGoalAssignmentConfirmTransferAndUnlink() {
        let goalA = UUID()
        let goalB = UUID()
        var assignment = TaskGoalAssignment(originalGoalID: goalA)

        _ = assignment.select(goalB)
        assignment.confirmTransfer()
        XCTAssertFalse(assignment.needsConfirmation)
        XCTAssertEqual(assignment.selectedGoalID, goalB)
        XCTAssertTrue(assignment.hasChanges)

        // فك الارتباط (اختيار بدون هدف) لا يتطلب تأكيد نقل.
        let clearOutcome = assignment.select(nil)
        XCTAssertEqual(clearOutcome, .applied(nil))
        XCTAssertNil(assignment.selectedGoalID)
        XCTAssertFalse(assignment.needsConfirmation)
        XCTAssertTrue(assignment.hasChanges)
    }
}
