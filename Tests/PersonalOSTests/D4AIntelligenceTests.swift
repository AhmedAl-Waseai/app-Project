import XCTest
import SwiftData
@testable import PersonalOS

/// D4-A: Unified Intelligence Quality & Recommendation Engine tests.
@MainActor
final class D4AIntelligenceTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "D4A.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    // MARK: - A. Evidence Quality & Epistemic Distinction

    func testRecommendationBasisDistinguishesFactInferenceAndPossibility() {
        XCTAssertEqual(RecommendationBasis.observedFact.title, "حقيقة مرصودة")
        XCTAssertEqual(RecommendationBasis.heuristicEstimate.title, "استنتاج تحليلي")
        XCTAssertEqual(RecommendationBasis.possibility.title, "احتمال مبدئي")

        let rec = UnifiedRecommendation(
            id: "epistemic-1",
            sourceEngine: .habitSmart,
            category: .habit,
            title: "اختبار التمييز المعرفي",
            explanation: "تفسير واضح",
            evidence: "دليل مرصود",
            priority: .secondary,
            confidence: .medium,
            dataSufficiency: .sufficient,
            basis: .possibility,
            suggestedAction: "خطوة اختيارية",
            observedContext: .habitDetail,
            timeWindowLabel: "آخر 14 يوماً",
            priorityReason: "دعم إضافي",
            invalidationCondition: "عند تسجيل إنجاز جديد"
        )

        XCTAssertEqual(rec.basis, .possibility)
        XCTAssertEqual(rec.timeWindowLabel, "آخر 14 يوماً")
        XCTAssertEqual(rec.priorityReason, "دعم إضافي")
        XCTAssertEqual(rec.invalidationCondition, "عند تسجيل إنجاز جديد")
        XCTAssertTrue(rec.isOptional)
    }

    func testInsufficientDataHabitAndGoalSuppressMisleadingPrimaryRecommendations() {
        let defaults = makeDefaults("InsufficientData")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10)) ?? .now
        let today = DayKey(date: now, calendar: cal)

        let brandNewHabit = Habit(name: "عادة جديدة")
        brandNewHabit.createdDayKey = today.rawValue

        let snap = HabitRecoveryCoordinator.evaluate(
            habit: brandNewHabit,
            allHabits: [brandNewHabit],
            today: today,
            calendar: cal,
            defaults: defaults,
            now: now
        )
        XCTAssertEqual(snap.state, .insufficientData)
        XCTAssertTrue(snap.recommendations.allSatisfy { $0.priority != .primary })
        XCTAssertTrue(snap.recommendations.allSatisfy { $0.dataSufficiency == .insufficient })

        let brandNewGoal = Goal(title: "هدف جديد بدون معطيات")
        brandNewGoal.createdAt = now
        let goalReport = GoalIntelligenceEngine.analyze(
            goal: brandNewGoal,
            allGoals: [brandNewGoal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(goalReport.state, .insufficientData)
        let goalRecs = GoalIntelligenceEngine.unifiedRecommendations(from: goalReport, observedAt: now, calendar: cal)
        XCTAssertTrue(goalRecs.allSatisfy { $0.dataSufficiency == .insufficient })
        XCTAssertTrue(goalRecs.allSatisfy { $0.priority != .primary })
    }

    // MARK: - B. Recommendation Aggregation, Deduplication & Conflict Resolution

    func testAggregatorDeduplicatesAcrossEnginesButPreservesDistinctEntityRecommendations() {
        let habitID = UUID()
        let now = Date()

        let recFromRecovery = UnifiedRecommendation(
            id: "habit-recovery-\(habitID.uuidString)",
            dedupKey: "habit:\(habitID.uuidString):recovery",
            sourceEngine: .habitRecovery,
            category: .recovery,
            title: "خطة عودة",
            explanation: "انقطاع قصير",
            evidence: "3 مرات فائتة",
            priority: .primary,
            confidence: .high,
            dataSufficiency: .sufficient,
            basis: .heuristicEstimate,
            suggestedAction: "ابدأ بالنسخة المصغرة",
            targetEntityID: habitID,
            observedContext: .habitDetail,
            observedAt: now
        )

        let duplicateFromPlanner = UnifiedRecommendation(
            id: "rec-recovery-habit-\(habitID.uuidString)",
            dedupKey: "habit:\(habitID.uuidString):recovery",
            sourceEngine: .dailyPlanner,
            category: .planning,
            title: "ابدأ بالنسخة المصغرة",
            explanation: "مكرر من المخطط",
            evidence: "نفس الدليل",
            priority: .secondary,
            confidence: .medium,
            dataSufficiency: .sufficient,
            basis: .heuristicEstimate,
            suggestedAction: "ابدأ بالنسخة المصغرة",
            targetEntityID: habitID,
            observedContext: .dailyPlan,
            observedAt: now
        )

        let distinctScheduleForSameHabit = UnifiedRecommendation(
            id: "soften-\(habitID.uuidString)",
            dedupKey: "habit:\(habitID.uuidString):schedule",
            sourceEngine: .habitSmart,
            category: .habit,
            title: "جرّب جدولاً أسبوعياً مرناً",
            explanation: "الالتزام اليومي منخفض",
            evidence: "التزام 35٪",
            priority: .secondary,
            confidence: .high,
            dataSufficiency: .sufficient,
            basis: .observedFact,
            suggestedAction: "تخفيف التكرار",
            targetEntityID: habitID,
            observedContext: .habitDetail,
            observedAt: now
        )

        let aggregated = RecommendationAggregator.aggregate(
            [recFromRecovery, duplicateFromPlanner, distinctScheduleForSameHabit],
            for: .dashboard,
            asOf: now,
            maxCount: 3
        )

        XCTAssertEqual(aggregated.count, 2, "Duplicate dedupKey must collapse while distinct dedupKey on same entity remains")
        XCTAssertEqual(aggregated.filter { $0.priority == .primary }.count, 1)
    }

    func testAggregatorResolvesConflictingWorkloadRecommendations() {
        let now = Date()
        let dayKey = "2026-12-11"

        let reduceLoad = UnifiedRecommendation(
            id: "rec-overload-\(dayKey)",
            dedupKey: "rec-overload-\(dayKey)",
            sourceEngine: .dailyPlanner,
            category: .workload,
            title: "خفّف ازدحام اليوم",
            explanation: "الحمل مفرط",
            evidence: "8 ساعات مخططة مقابل 6 متاحة",
            priority: .primary,
            confidence: .high,
            dataSufficiency: .sufficient,
            basis: .heuristicEstimate,
            suggestedAction: "رحّل مهمة للغد",
            observedContext: .dailyPlan,
            observedAt: now,
            conflictGroup: "workload:daily:\(dayKey)",
            conflictPolarity: "reduce"
        )

        let expandLoad = UnifiedRecommendation(
            id: "rec-free-slot-\(UUID().uuidString)",
            dedupKey: "rec-free-slot-1",
            sourceEngine: .dailyPlanner,
            category: .planning,
            title: "أضف مهمة في الفترة المتاحة",
            explanation: "توجد نافذة فارغة",
            evidence: "30 دقيقة متاحة",
            priority: .secondary,
            confidence: .medium,
            dataSufficiency: .sufficient,
            basis: .heuristicEstimate,
            suggestedAction: "أضف مهمة",
            observedContext: .dailyPlan,
            observedAt: now,
            conflictGroup: "workload:daily:\(dayKey)",
            conflictPolarity: "expand"
        )

        let aggregated = RecommendationAggregator.aggregate(
            [reduceLoad, expandLoad],
            for: .dailyPlan,
            asOf: now,
            maxCount: 3
        )

        XCTAssertEqual(aggregated.count, 1)
        XCTAssertEqual(aggregated.first?.id, reduceLoad.id)
    }

    func testDailyPlannerDoesNotEmitFreeSlotRecommendationWhenOverloaded() {
        let defaults = makeDefaults("OverloadedPlanner")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 9)) ?? .now
        let today = DayKey(date: now, calendar: cal)

        let t1 = DailyTask(title: "مهمة طويلة 1", day: now)
        let t2 = DailyTask(title: "مهمة طويلة 2", day: now)
        let t3 = DailyTask(title: "مهمة غير مجدولة", day: now)
        DailyPlannerEngine.scheduleTask(t1.id, startMinute: 9 * 60, durationMinutes: 360, defaults: defaults)
        DailyPlannerEngine.scheduleTask(t2.id, startMinute: 15 * 60, durationMinutes: 360, defaults: defaults)

        let report = DailyPlannerEngine.analyzeDay(
            for: today,
            tasks: [t1, t2, t3],
            now: now,
            calendar: cal,
            defaults: defaults
        )

        XCTAssertEqual(report.plan.workload.level, .overloaded)
        XCTAssertFalse(report.recommendations.contains { $0.id.hasPrefix("rec-free-slot-") })
    }

    func testAggregatorFiltersExpiredAndDeletedEntities() {
        let now = Date()
        let activeID = UUID()
        let deletedID = UUID()

        let expired = UnifiedRecommendation(
            id: "expired",
            sourceEngine: .dailyPlanner,
            category: .planning,
            title: "منتهية",
            explanation: "انتهى وقتها",
            evidence: "أمس",
            priority: .primary,
            confidence: .high,
            basis: .observedFact,
            suggestedAction: nil,
            targetEntityID: activeID,
            observedContext: .dashboard,
            observedAt: now.addingTimeInterval(-3600),
            validUntil: now.addingTimeInterval(-60)
        )

        let deleted = UnifiedRecommendation(
            id: "deleted",
            sourceEngine: .goalIntelligence,
            category: .goal,
            title: "هدف محذوف",
            explanation: "غير موجود",
            evidence: "قديم",
            priority: .primary,
            confidence: .high,
            basis: .observedFact,
            suggestedAction: nil,
            targetEntityID: deletedID,
            observedContext: .dashboard,
            observedAt: now
        )

        let valid = UnifiedRecommendation(
            id: "valid",
            sourceEngine: .habitRecovery,
            category: .recovery,
            title: "توصية نشطة",
            explanation: "صالحة",
            evidence: "اليوم",
            priority: .secondary,
            confidence: .high,
            basis: .observedFact,
            suggestedAction: "نفّذ الآن",
            targetEntityID: activeID,
            observedContext: .dashboard,
            observedAt: now
        )

        let aggregated = RecommendationAggregator.aggregate(
            [expired, deleted, valid],
            for: .dashboard,
            asOf: now,
            maxCount: 3,
            validEntityIDs: [activeID]
        )

        XCTAssertEqual(aggregated.map(\.id), ["valid"])
        XCTAssertEqual(aggregated.first?.priority, .primary)
    }

    // MARK: - C. Priority, Confidence & Thresholds

    func testAggregatorCapsAtThreeAndNeverPromotesLowConfidenceOrInsufficientToPrimary() {
        let now = Date()
        let lowConfidence = UnifiedRecommendation(
            id: "low-conf",
            sourceEngine: .habitSmart,
            category: .habit,
            title: "ثقة منخفضة",
            explanation: "احتمال ضعيف",
            evidence: "عينة صغيرة",
            priority: .primary,
            confidence: .low,
            dataSufficiency: .limited,
            basis: .possibility,
            suggestedAction: nil,
            observedContext: .dashboard,
            observedAt: now
        )

        let insufficient = UnifiedRecommendation(
            id: "insufficient",
            sourceEngine: .weeklyReview,
            category: .review,
            title: "نقص بيانات",
            explanation: "لا توجد بيانات",
            evidence: "0 أيام",
            priority: .primary,
            confidence: .high,
            dataSufficiency: .insufficient,
            basis: .observedFact,
            suggestedAction: nil,
            observedContext: .dashboard,
            observedAt: now
        )

        let onlyLow = RecommendationAggregator.aggregate([lowConfidence], for: .dashboard, asOf: now, maxCount: 3)
        XCTAssertEqual(onlyLow.first?.priority, .secondary, "Low confidence recommendation must never become primary")

        let onlyInsufficient = RecommendationAggregator.aggregate([insufficient], for: .dashboard, asOf: now, maxCount: 3)
        XCTAssertEqual(onlyInsufficient.first?.priority, .low, "Insufficient data recommendation must stay low priority")

        // When supported items exist, insufficient items are suppressed and maxCount is respected
        let supported = (1...4).map { idx in
            UnifiedRecommendation(
                id: "sup-\(idx)",
                sourceEngine: .dailyPlanner,
                category: .planning,
                title: "توصية \(idx)",
                explanation: "شرح",
                evidence: "دليل",
                priority: idx == 1 ? .primary : .secondary,
                confidence: .high,
                dataSufficiency: .sufficient,
                basis: .observedFact,
                suggestedAction: "إجراء",
                observedContext: .dashboard,
                observedAt: now
            )
        }
        let capped = RecommendationAggregator.aggregate(supported + [insufficient], for: .dashboard, asOf: now, maxCount: 3)
        XCTAssertEqual(capped.count, 3)
        XCTAssertFalse(capped.contains { $0.id == "insufficient" })
        XCTAssertEqual(capped.filter { $0.priority == .primary }.count, 1)
    }

    // MARK: - D. Goal & Weekly Review Target Integrity

    func testWeeklyReviewUnifiedRecommendationsPopulateTargetEntityIDAndRespectInsufficientData() {
        let defaults = makeDefaults("WeeklyReviewUnified")
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10)) ?? .now

        // 1. Empty week -> insufficient data -> priority .low
        let emptyReport = WeeklyReviewEngine.analyze(
            weekContaining: now,
            now: now,
            calendar: cal,
            defaults: defaults
        )
        let emptyUnified = WeeklyReviewEngine.unifiedRecommendations(from: emptyReport, observedAt: now, calendar: cal)
        XCTAssertEqual(emptyUnified.first?.dataSufficiency, .insufficient)
        XCTAssertEqual(emptyUnified.first?.priority, .low)

        // 2. Stalled goal -> targetEntityID must match goal.id
        let stalledGoal = Goal(title: "هدف متوقف")
        stalledGoal.createdAt = cal.date(byAdding: .day, value: -20, to: now) ?? now
        let populatedReport = WeeklyReviewEngine.analyze(
            weekContaining: now,
            goals: [stalledGoal],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        let populatedUnified = WeeklyReviewEngine.unifiedRecommendations(from: populatedReport, observedAt: now, calendar: cal)
        if let goalRec = populatedUnified.first(where: { $0.category == .goal }) {
            XCTAssertEqual(goalRec.targetEntityID, stalledGoal.id)
        }
    }

    // MARK: - E. Habit Rest Day & Recovery Suppression

    func testHabitRecoveryCoordinatorSuppressesRecommendationsOnRestAndPausedDays() {
        let defaults = makeDefaults("RestSuppression")
        let cal = Calendar.gregorian()
        // 2026-12-11 is Friday (weekday = 6)
        let friday = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10)) ?? .now
        let fridayKey = DayKey(date: friday, calendar: cal)

        let habit = Habit(name: "تمارين", targetWeekdays: [1, 3, 5]) // Sun, Tue, Thu only
        habit.createdDayKey = fridayKey.adding(days: -14).rawValue

        let restSnap = HabitRecoveryCoordinator.evaluate(
            habit: habit,
            allHabits: [habit],
            today: fridayKey,
            calendar: cal,
            defaults: defaults,
            now: friday
        )
        XCTAssertTrue(restSnap.isRestOrPausedToday)
        XCTAssertTrue(restSnap.recommendations.isEmpty)
    }

    // MARK: - F. Cache Invalidation & Pruning in IntelligencePresentationStore

    func testPresentationStoreInvalidatesOnScheduleEditAndPrunesDeletedGoals() {
        let defaults = makeDefaults("StoreCache")
        let store = IntelligencePresentationStore()
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10)) ?? .now
        let today = DayKey(date: now, calendar: cal)

        let task = DailyTask(title: "مهمة قابلة للسحب", day: now)
        let firstPlan = store.dailyPlanPresentation(
            for: today,
            tasks: [task],
            habits: [],
            goals: [],
            links: [],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertTrue(firstPlan.dayPlanSummary.blocks.isEmpty)
        XCTAssertEqual(firstPlan.dayPlanSummary.unscheduled.count, 1)

        // Schedule task via TaskPlanMetaStore (tasks.count and doneTasks stay identical!)
        DailyPlannerEngine.scheduleTask(task.id, startMinute: 11 * 60, durationMinutes: 45, defaults: defaults)

        let updatedPlan = store.dailyPlanPresentation(
            for: today,
            tasks: [task],
            habits: [],
            goals: [],
            links: [],
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(updatedPlan.dayPlanSummary.blocks.count, 1)
        XCTAssertEqual(updatedPlan.dayPlanSummary.blocks.first?.startMinute, 11 * 60)

        // Goal pruning when a goal is removed from allGoals
        let g1 = Goal(title: "هدف 1")
        let g2 = Goal(title: "هدف 2")
        _ = store.goalPresentation(
            for: g1,
            allGoals: [g1, g2],
            tasks: [],
            links: [],
            habits: [],
            extended: GoalExtendedData(),
            now: now,
            calendar: cal,
            defaults: defaults
        )
        _ = store.goalPresentation(
            for: g2,
            allGoals: [g1, g2],
            tasks: [],
            links: [],
            habits: [],
            extended: GoalExtendedData(),
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertEqual(store.cachedGoals.count, 2)

        // Now g1 is deleted; only g2 remains in allGoals
        _ = store.goalPresentation(
            for: g2,
            allGoals: [g2],
            tasks: [],
            links: [],
            habits: [],
            extended: GoalExtendedData(),
            now: now,
            calendar: cal,
            defaults: defaults
        )
        XCTAssertNil(store.cachedGoals[g1.id])
        XCTAssertNotNil(store.cachedGoals[g2.id])
    }

    // MARK: - G. Activity & Rewards Integrity

    func testIntelligenceAggregationAndCachingNeverRecordEventsOrAwardXP() {
        let defaults = makeDefaults("NoXP")
        let store = IntelligencePresentationStore()
        let cal = Calendar.gregorian()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 10)) ?? .now
        let today = DayKey(date: now, calendar: cal)

        let habit = Habit(name: "قراءة")
        habit.createdDayKey = today.adding(days: -10).rawValue
        let task = DailyTask(title: "مهمة", day: now)
        let goal = Goal(title: "هدف")

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let eventsBefore = ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count

        _ = store.habitPresentations(habits: [habit], today: today, calendar: cal, defaults: defaults, now: now)
        _ = store.dailyPlanPresentation(for: today, tasks: [task], habits: [habit], goals: [goal], links: [], now: now, calendar: cal, defaults: defaults)
        _ = store.weeklyReviewPresentation(weekContaining: now, habits: [habit], tasks: [task], goals: [goal], links: [], sleepLogs: [], now: now, calendar: cal, defaults: defaults)

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(
            ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count,
            eventsBefore
        )
    }
}
