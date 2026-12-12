import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class Phase11ReleaseReadinessTests: XCTestCase {
    private var containers: [ModelContainer] = []

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeDefaults(_ suffix: String) -> UserDefaults {
        let suite = "Phase11ReleaseReadinessTests.\(suffix).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeInMemoryContext() -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return ModelContext(container)
    }

    func testBackupAndMergeRestoreCoversPhases6To9Sidecars() throws {
        let exportDefaults = makeDefaults("export")
        let restoreDefaults = makeDefaults("restore")
        let exportContext = makeInMemoryContext()
        let restoreContext = makeInMemoryContext()

        let goalID = UUID()
        let habitID = UUID()
        let savingsGoalID = UUID()

        // 1. Phase 6: Courses & Knowledge
        let course = LearningCourse(
            title: "إتقان SwiftUI",
            provider: "Apple",
            skillName: "iOS",
            status: .inProgress,
            lessons: [LearningLesson(title: "المقدمة", durationMinutes: 20, isCompleted: true)],
            linkedGoalID: goalID,
            linkedHabitID: habitID
        )
        LearningKnowledgeStore.upsertCourse(course, defaults: exportDefaults)

        let entry = KnowledgeEntry(
            kind: .highlight,
            title: "مبدأ البساطة",
            content: "الواجهات الهادئة ترفع التركيز",
            sourcePage: 15,
            tags: ["تصميم"],
            linkedCourseID: course.id,
            linkedGoalID: goalID
        )
        LearningKnowledgeStore.upsertKnowledge(entry, defaults: exportDefaults)

        // 2. Phase 7: Weekly Review
        let review = WeeklyReviewEntry(
            periodKey: "2026-W50",
            periodTitle: "الأسبوع 50",
            energyRating: 5,
            wins: "إنهاء جاهزية الإصدار 2.0",
            challenges: "اختبارات الأداء",
            nextFocus: "المراجعة النهائية"
        )
        AnalyticsCenterEngine.saveReview(review, defaults: exportDefaults)

        // 3. Phase 8: Focus Sessions
        _ = WellbeingIntelligenceEngine.recordFocusSession(
            title: "مراجعة معمارية",
            durationMinutes: 50,
            defaults: exportDefaults
        )

        // 4. Phase 9: Finance Expansion & Collections
        FinanceExpansionEngine.linkSavingsGoal(savingsGoalID, toMainGoal: goalID, defaults: exportDefaults)
        FinanceExpansionEngine.saveRates(
            [
                CurrencyExchangeRate(code: "SAR", nameAr: "ريال سعودي", rateToBase: 1.0),
                CurrencyExchangeRate(code: "USD", nameAr: "دولار أمريكي", rateToBase: 3.75),
                CurrencyExchangeRate(code: "GBP", nameAr: "جنيه إسترليني", rateToBase: 4.80)
            ],
            defaults: exportDefaults
        )

        let collection = PersonalCollection(
            title: "موارد 2.0",
            kind: .templates,
            linkedGoalID: goalID,
            items: [CollectionAssetItem(title: "قائمة الإطلاق", detail: "Release Checklist")]
        )
        CollectionsStore.upsert(collection, defaults: exportDefaults)

        // Export & Restore
        let data = try BackupService.export(from: exportContext, defaults: exportDefaults)
        let summary = try BackupService.restore(data, into: restoreContext, defaults: restoreDefaults)

        XCTAssertEqual(summary.learningCoursesAdded, 1)
        XCTAssertEqual(summary.knowledgeEntriesAdded, 1)
        XCTAssertEqual(summary.analyticsReviewsAdded, 1)
        XCTAssertEqual(summary.focusSessionsAdded, 1)
        XCTAssertEqual(summary.financeGoalLinksAdded, 1)
        XCTAssertEqual(summary.collectionsAdded, 1)

        XCTAssertEqual(LearningKnowledgeStore.loadCourses(defaults: restoreDefaults).first?.title, "إتقان SwiftUI")
        XCTAssertEqual(LearningKnowledgeStore.loadKnowledge(defaults: restoreDefaults).first?.title, "مبدأ البساطة")
        XCTAssertEqual(AnalyticsCenterEngine.loadReviews(defaults: restoreDefaults).first?.periodKey, "2026-W50")
        XCTAssertEqual(WellbeingIntelligenceEngine.loadFocusSessions(defaults: restoreDefaults).first?.durationMinutes, 50)
        XCTAssertEqual(FinanceExpansionEngine.linkedMainGoalID(forSavingsGoal: savingsGoalID, defaults: restoreDefaults), goalID)
        XCTAssertTrue(FinanceExpansionEngine.loadRates(defaults: restoreDefaults).contains(where: { $0.code == "GBP" }))
        XCTAssertEqual(CollectionsStore.loadAll(defaults: restoreDefaults).first?.items.count, 1)

        // Idempotent second restore should not duplicate any sidecar items
        let secondSummary = try BackupService.restore(data, into: restoreContext, defaults: restoreDefaults)
        XCTAssertEqual(secondSummary.learningCoursesAdded, 0)
        XCTAssertEqual(secondSummary.knowledgeEntriesAdded, 0)
        XCTAssertEqual(secondSummary.analyticsReviewsAdded, 0)
        XCTAssertEqual(secondSummary.focusSessionsAdded, 0)
        XCTAssertEqual(secondSummary.financeGoalLinksAdded, 0)
        XCTAssertEqual(secondSummary.collectionsAdded, 0)
    }

    func testAnalyticsAndPlannerScalePerformance() throws {
        let defaults = makeDefaults("scale")
        let context = makeInMemoryContext()
        let today = DayKey.today(calendar: .gregorian())

        var habits: [Habit] = []
        for i in 0..<40 {
            let habit = Habit(name: "عادة \(i)")
            habit.createdDayKey = today.adding(days: -30).rawValue
            habit.reminderMinutes = 480 + (i % 8) * 30
            context.insert(habit)
            habits.append(habit)
        }

        var tasks: [DailyTask] = []
        for i in 0..<150 {
            let day = today.adding(days: -(i % 30)).date()
            let task = DailyTask(title: "مهمة \(i)", day: day)
            if i % 3 == 0 {
                task.isDone = true
                task.completedAt = day
            }
            context.insert(task)
            tasks.append(task)
            if i % 4 == 0 {
                DailyPlannerEngine.scheduleTask(task.id, startMinute: 540 + (i % 6) * 45, durationMinutes: 30, defaults: defaults)
            }
        }

        var goals: [Goal] = []
        for i in 0..<10 {
            let goal = Goal(title: "هدف \(i)", details: "")
            context.insert(goal)
            goals.append(goal)
        }

        let startTime = Date()
        let snapshot = AnalyticsCenterEngine.buildSnapshot(
            period: .year,
            habits: habits,
            tasks: tasks,
            goals: goals,
            goalLinks: [],
            sleepLogs: [],
            financeTransactions: [],
            today: today,
            defaults: defaults
        )
        let dayPlan = DailyPlannerEngine.buildDayPlan(
            for: today,
            tasks: tasks,
            habits: habits,
            defaults: defaults
        )
        let elapsed = Date().timeIntervalSince(startTime)

        XCTAssertEqual(snapshot.activeHabitsCount, 40)
        XCTAssertGreaterThan(snapshot.tasksTotal, 0)
        XCTAssertFalse(dayPlan.blocks.isEmpty)
        XCTAssertLessThan(elapsed, 2.0)
    }
}
