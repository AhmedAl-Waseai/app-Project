import XCTest
import SwiftData
@testable import PersonalOS

/// D4-B: Intelligence Experience & Action Integration tests (all 14 scenarios).
@MainActor
final class D4BIntelligenceExperienceTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "D4B.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeIsolatedContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: AppSchemaV6.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: AppMigrationPlan.self, configurations: [config])
    }

    private func makeRecommendation(
        id: String = "rec-test-1",
        dedupKey: String = "test:rec:1",
        sourceEngine: RecommendationSourceEngine = .dailyPlanner,
        category: RecommendationCategory = .planning,
        title: String = "جدول مهمة مقترح",
        explanation: String = "توجد فترة فراغ مناسبة خلال الصباح.",
        evidence: String = "09:00 - 10:00 متاحة",
        priority: RecommendationPriority = .primary,
        confidence: RecommendationConfidence = .high,
        dataSufficiency: RecommendationDataSufficiency = .sufficient,
        basis: RecommendationBasis = .observedFact,
        suggestedAction: String? = "جدولة الآن",
        targetEntityID: UUID? = nil,
        validUntil: Date? = nil,
        timeWindowLabel: String? = "اليوم صباحاً",
        priorityReason: String? = "تناسب المدة المتاحة",
        invalidationCondition: String? = "عند جدولة المهمة يدوياً"
    ) -> UnifiedRecommendation {
        UnifiedRecommendation(
            id: id,
            dedupKey: dedupKey,
            sourceEngine: sourceEngine,
            category: category,
            title: title,
            explanation: explanation,
            evidence: evidence,
            priority: priority,
            confidence: confidence,
            dataSufficiency: dataSufficiency,
            basis: basis,
            suggestedAction: suggestedAction,
            targetEntityID: targetEntityID,
            observedContext: .dashboard,
            observedAt: .now,
            validUntil: validUntil,
            timeWindowLabel: timeWindowLabel,
            priorityReason: priorityReason,
            invalidationCondition: invalidationCondition
        )
    }

    // 1. Explanation display
    func testUnifiedRecommendationDisplayFieldsExposesExplanationMetadata() {
        let rec = makeRecommendation()
        let fields = UnifiedRecommendationDisplayFields(from: rec)

        XCTAssertEqual(fields.title, "جدول مهمة مقترح")
        XCTAssertEqual(fields.explanation, "توجد فترة فراغ مناسبة خلال الصباح.")
        XCTAssertEqual(fields.evidence, "09:00 - 10:00 متاحة")
        XCTAssertEqual(fields.sourceEngineTitle, RecommendationSourceEngine.dailyPlanner.title)
        XCTAssertEqual(fields.confidenceTitle, "ثقة عالية")
        XCTAssertEqual(fields.sufficiencyTitle, "بيانات كافية")
        XCTAssertEqual(fields.timeWindowLabel, "اليوم صباحاً")
        XCTAssertEqual(fields.priorityReason, "تناسب المدة المتاحة")
        XCTAssertEqual(fields.invalidationCondition, "عند جدولة المهمة يدوياً")
        XCTAssertTrue(fields.hasExpandableDetails)
    }

    // 2. Distinguishing all 3 evidence types
    func testDisplayFieldsDistinguishAllThreeEvidenceBasisTypes() {
        let fact = UnifiedRecommendationDisplayFields(from: makeRecommendation(basis: .observedFact))
        let inference = UnifiedRecommendationDisplayFields(from: makeRecommendation(basis: .heuristicEstimate))
        let possibility = UnifiedRecommendationDisplayFields(from: makeRecommendation(basis: .possibility))

        XCTAssertEqual(fact.basisTitle, "حقيقة مرصودة")
        XCTAssertEqual(inference.basisTitle, "استنتاج تحليلي")
        XCTAssertEqual(possibility.basisTitle, "احتمال مبدئي")
        XCTAssertNotEqual(fact.basisTitle, inference.basisTitle)
        XCTAssertNotEqual(inference.basisTitle, possibility.basisTitle)
    }

    // 3. Omitting unavailable fields
    func testDisplayFieldsOmitUnavailableOrEmptyFieldsWithoutFabrication() {
        let minimal = makeRecommendation(
            explanation: "   ",
            evidence: "",
            validUntil: nil,
            timeWindowLabel: nil,
            priorityReason: "",
            invalidationCondition: nil
        )
        let fields = UnifiedRecommendationDisplayFields(from: minimal)

        XCTAssertNil(fields.explanation)
        XCTAssertNil(fields.evidence)
        XCTAssertNil(fields.timeWindowLabel)
        XCTAssertNil(fields.priorityReason)
        XCTAssertNil(fields.invalidationCondition)
        XCTAssertNil(fields.validUntilText)
        XCTAssertFalse(fields.hasExpandableDetails)
    }

    // 4. Accepting recommendation without unauthorized mutation
    func testAcceptingRecommendationPersistsStateWithoutMutatingUserData() {
        let defaults = makeDefaults("Accept")
        let task = DailyTask(title: "مهمة للاختبار", day: .now)
        let taskID: UUID = task.id
        let rec = makeRecommendation(targetEntityID: taskID)

        RecommendationStateStore.accept(rec, defaults: defaults)

        XCTAssertEqual(RecommendationStateStore.lifecycleState(for: rec, defaults: defaults), .accepted)
        XCTAssertFalse(RecommendationStateStore.isHidden(rec, defaults: defaults))
        XCTAssertFalse(task.isDone)
        XCTAssertNil(TaskPlanMetaStore.load(for: taskID, defaults: defaults).reminderMinutes)
    }

    // 5. Dismissing recommendation & preventing immediate return unless evidence changes
    func testDismissingRecommendationHidesItUntilEvidenceChanges() {
        let defaults = makeDefaults("Dismiss")
        let rec = makeRecommendation(evidence: "انقطاع 3 أيام")

        RecommendationStateStore.dismiss(rec, defaults: defaults)
        XCTAssertEqual(RecommendationStateStore.lifecycleState(for: rec, defaults: defaults), .dismissed)
        XCTAssertTrue(RecommendationStateStore.isHidden(rec, defaults: defaults))

        // Same evidence -> remains hidden
        let sameRec = makeRecommendation(evidence: "انقطاع 3 أيام")
        XCTAssertTrue(RecommendationStateStore.isHidden(sameRec, defaults: defaults))

        // Real evidence change -> becomes visible again
        let updatedEvidenceRec = makeRecommendation(evidence: "انقطاع 5 أيام")
        XCTAssertFalse(RecommendationStateStore.isHidden(updatedEvidenceRec, defaults: defaults))
        XCTAssertEqual(RecommendationStateStore.lifecycleState(for: updatedEvidenceRec, defaults: defaults), .pending)
    }

    // 6. Snoozing recommendation & respecting return time
    func testSnoozingRecommendationHidesUntilSnoozeDeadline() {
        let defaults = makeDefaults("Snooze")
        let now = Date()
        let rec = makeRecommendation()

        RecommendationStateStore.snooze(rec, option: .laterToday, asOf: now, defaults: defaults)
        XCTAssertEqual(RecommendationStateStore.lifecycleState(for: rec, asOf: now, defaults: defaults), .snoozed)
        XCTAssertTrue(RecommendationStateStore.isHidden(rec, asOf: now, defaults: defaults))

        let tomorrow = now.addingTimeInterval(24 * 3600)
        XCTAssertEqual(RecommendationStateStore.lifecycleState(for: rec, asOf: tomorrow, defaults: defaults), .pending)
        XCTAssertFalse(RecommendationStateStore.isHidden(rec, asOf: tomorrow, defaults: defaults))
    }

    // 7. Executing action via native service + Undo
    func testExecutingNativeActionsAndUndoingRestoresPreviousState() throws {
        let defaults = makeDefaults("ExecuteUndo")
        let container = try makeIsolatedContainer()
        let context = container.mainContext
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 8)) ?? .now
        let today = DayKey(date: now, calendar: cal)

        // A. Busy Day
        let overloadRec = makeRecommendation(
            id: "rec-overload-\(today.rawValue)",
            dedupKey: "rec-overload-\(today.rawValue)",
            category: .workload
        )
        let busyOutcome = RecommendationActionService.execute(overloadRec, defaults: defaults, now: now, calendar: cal)
        guard case .executed(let busyUndo?) = busyOutcome else {
            return XCTFail("Expected executed outcome with undo token for busy day")
        }
        XCTAssertEqual(defaults.string(forKey: AppSettingsKeys.busyDayKey), today.rawValue)
        RecommendationActionService.undo(busyUndo, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? "", "")

        // B. Schedule Task in Planner
        let task = DailyTask(title: "مهمة للمخطط", day: now)
        let taskID: UUID = task.id
        context.insert(task)
        let scheduleRec = makeRecommendation(
            id: "rec-free-slot-\(taskID.uuidString)",
            dedupKey: "rec-free-slot-\(taskID.uuidString)",
            category: .planning,
            evidence: "10:30 - 11:30 متاحة",
            targetEntityID: taskID
        )
        let schedOutcome = RecommendationActionService.execute(
            scheduleRec,
            tasks: [task],
            context: context,
            defaults: defaults,
            now: now,
            calendar: cal
        )
        guard case .executed(let schedUndo?) = schedOutcome else {
            return XCTFail("Expected executed outcome with undo token for task scheduling")
        }
        XCTAssertEqual(TaskPlanMetaStore.load(for: taskID, defaults: defaults).reminderMinutes, 10 * 60 + 30)
        RecommendationActionService.undo(schedUndo, context: context, defaults: defaults)
        XCTAssertNil(TaskPlanMetaStore.load(for: taskID, defaults: defaults).reminderMinutes)

        // C. Pause Goal to Reduce Load
        let goal = Goal(title: "هدف مزدحم")
        let goalID: UUID = goal.id
        context.insert(goal)
        try context.save()
        let goalRec = makeRecommendation(
            id: "goal-pause-\(goalID.uuidString)",
            dedupKey: "goal:\(goalID.uuidString):reduceActiveGoalLoad",
            sourceEngine: .goalIntelligence,
            category: .goal,
            targetEntityID: goalID
        )
        let goalOutcome = RecommendationActionService.execute(
            goalRec,
            goals: [goal],
            context: context,
            defaults: defaults,
            now: now,
            calendar: cal
        )
        guard case .executed(let goalUndo?) = goalOutcome else {
            return XCTFail("Expected executed outcome with undo token for goal pause")
        }
        XCTAssertEqual(goal.status, .paused)
        RecommendationActionService.undo(goalUndo, goals: [goal], context: context, defaults: defaults)
        XCTAssertEqual(goal.status, .active)
    }

    // 8. Preventing duplicate execution
    func testDuplicateExecutionIsBlockedAfterActionCompletes() {
        let defaults = makeDefaults("DuplicateExec")
        let today = DayKey.today(calendar: .gregorian())
        let overloadRec = makeRecommendation(
            id: "rec-overload-\(today.rawValue)",
            dedupKey: "rec-overload-\(today.rawValue)",
            category: .workload
        )

        XCTAssertTrue(RecommendationStateStore.canExecute(overloadRec, defaults: defaults))
        let first = RecommendationActionService.execute(overloadRec, defaults: defaults)
        guard case .executed = first else {
            return XCTFail("First execution should succeed")
        }

        XCTAssertFalse(RecommendationStateStore.canExecute(overloadRec, defaults: defaults))
        let second = RecommendationActionService.execute(overloadRec, defaults: defaults)
        XCTAssertEqual(second, RecommendationExecutionOutcome.alreadyExecuted)
    }

    // 9. Handling recommendation expiration
    func testExpiredRecommendationIsHiddenAndCannotExecute() {
        let defaults = makeDefaults("Expired")
        let now = Date()
        let expiredRec = makeRecommendation(
            id: "rec-overload-expired",
            dedupKey: "rec-overload-expired",
            category: .workload,
            validUntil: now.addingTimeInterval(-60)
        )

        XCTAssertTrue(RecommendationStateStore.isHidden(expiredRec, asOf: now, defaults: defaults))
        XCTAssertFalse(RecommendationStateStore.canExecute(expiredRec, asOf: now, defaults: defaults))
        XCTAssertTrue(RecommendationStateStore.filterVisible([expiredRec], asOf: now, defaults: defaults).isEmpty)
    }

    // 10. Handling deleted/archived entity
    func testDeletedOrArchivedEntityIsFilteredAndPruned() {
        let defaults = makeDefaults("DeletedEntity")
        let deletedID = UUID()
        let activeID = UUID()

        let deletedRec = makeRecommendation(id: "r-del", dedupKey: "k-del", targetEntityID: deletedID)
        let activeRec = makeRecommendation(id: "r-act", dedupKey: "k-act", targetEntityID: activeID)

        RecommendationStateStore.accept(deletedRec, defaults: defaults)
        RecommendationStateStore.accept(activeRec, defaults: defaults)

        RecommendationStateStore.prune(validEntityIDs: [activeID], defaults: defaults)
        let remaining = RecommendationStateStore.loadAll(defaults: defaults)
        XCTAssertNil(remaining["k-del"])
        XCTAssertNotNil(remaining["k-act"])

        let visible = RecommendationStateStore.filterVisible([deletedRec, activeRec], validEntityIDs: [activeID], defaults: defaults)
        XCTAssertEqual(visible.map(\.id), ["r-act"])
    }

    // 11. Zero XP & zero ActivityEvents from accept/dismiss/snooze/execute
    func testRecommendationLifecycleAndExecutionAwardZeroXPAndRecordZeroActivityEvents() throws {
        let defaults = makeDefaults("ZeroXP")
        let container = try makeIsolatedContainer()
        let context = container.mainContext
        let now = Date()
        let task = DailyTask(title: "مهمة بدون XP", day: now)
        let taskID: UUID = task.id
        context.insert(task)

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let eventsBefore = ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count

        let rec = makeRecommendation(
            id: "rec-free-slot-\(taskID.uuidString)",
            dedupKey: "rec-free-slot-\(taskID.uuidString)",
            category: .planning,
            evidence: "11:00 - 11:30 متاحة",
            targetEntityID: taskID
        )
        RecommendationStateStore.accept(rec, asOf: now, defaults: defaults)
        RecommendationStateStore.snooze(rec, option: .laterToday, asOf: now, defaults: defaults)
        RecommendationStateStore.dismiss(rec, asOf: now, defaults: defaults)
        RecommendationStateStore.clearState(forDedupKey: rec.dedupKey, defaults: defaults)
        _ = RecommendationActionService.execute(rec, tasks: [task], context: context, defaults: defaults, now: now)

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(
            ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count,
            eventsBefore
        )
    }

    // 12. Non-duplication of recommendations across pages/contexts
    func testSameRecommendationDismissedInOneContextStaysHiddenAcrossPages() {
        let defaults = makeDefaults("CrossPage")
        let habitID = UUID()
        let dashboardCopy = makeRecommendation(
            id: "dash-habit-\(habitID.uuidString)",
            dedupKey: "habit:\(habitID.uuidString):recovery",
            sourceEngine: .habitRecovery,
            category: .recovery,
            targetEntityID: habitID
        )
        let habitDetailCopy = makeRecommendation(
            id: "detail-habit-\(habitID.uuidString)",
            dedupKey: "habit:\(habitID.uuidString):recovery",
            sourceEngine: .habitRecovery,
            category: .recovery,
            targetEntityID: habitID
        )

        RecommendationStateStore.dismiss(dashboardCopy, defaults: defaults)
        XCTAssertTrue(RecommendationStateStore.filterVisible([habitDetailCopy], defaults: defaults).isEmpty)
    }

    // 13. Graceful behavior when recommendations are empty
    func testEmptyRecommendationsFilterGracefullyWithoutErrors() {
        let defaults = makeDefaults("Empty")
        let visible = RecommendationStateStore.filterVisible([], defaults: defaults)
        XCTAssertTrue(visible.isEmpty)
        RecommendationStateStore.prune(validEntityIDs: [], defaults: defaults)
        XCTAssertTrue(RecommendationStateStore.loadAll(defaults: defaults).isEmpty)
    }

    // 14. Preserving iPhone & Mac dashboard/planner behavior
    func testDashboardSelectionRespectsStateStoreAndPreservesPrimarySelection() {
        let defaults = makeDefaults("DashboardPreserved")
        let now = Date()
        let today = DayKey(date: now, calendar: .gregorian())

        let first = makeRecommendation(id: "r1", dedupKey: "k1", priority: .primary)
        let second = makeRecommendation(id: "r2", dedupKey: "k2", priority: .secondary)

        let selectedBefore = DashboardPresentationBuilder.selectPrimaryRecommendation(
            from: [first, second],
            today: today,
            now: now,
            defaults: defaults
        )
        XCTAssertEqual(selectedBefore?.id, "r1")

        RecommendationStateStore.dismiss(first, asOf: now, defaults: defaults)

        let selectedAfter = DashboardPresentationBuilder.selectPrimaryRecommendation(
            from: [first, second],
            today: today,
            now: now,
            defaults: defaults
        )
        XCTAssertEqual(selectedAfter?.id, "r2")
    }
}
