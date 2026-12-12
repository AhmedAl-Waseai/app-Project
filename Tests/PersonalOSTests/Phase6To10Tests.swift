import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class Phase6To10Tests: XCTestCase {
    private var containers: [ModelContainer] = []

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeDefaults(_ suffix: String) -> UserDefaults {
        let suite = "Phase6To10Tests.\(suffix).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeInMemoryContext() throws -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return ModelContext(container)
    }

    // MARK: - Phase 6: Library, Learning & Personal Knowledge

    func testLearningCourseLessonToggleAndKnowledgeSearch() {
        let defaults = makeDefaults("Phase6")
        let goalID = UUID()
        let habitID = UUID()

        let lesson1 = LearningLesson(title: "الدرس الأول", durationMinutes: 25, isCompleted: false)
        let lesson2 = LearningLesson(title: "الدرس الثاني", durationMinutes: 35, isCompleted: false)
        let course = LearningCourse(
            title: "هندسة Swift",
            provider: "Apple",
            skillName: "iOS",
            status: .planned,
            lessons: [lesson1, lesson2],
            linkedGoalID: goalID,
            linkedHabitID: habitID
        )
        LearningKnowledgeStore.upsertCourse(course, defaults: defaults)

        let afterFirst = LearningKnowledgeStore.toggleLesson(lesson1.id, in: course.id, defaults: defaults)
        XCTAssertEqual(afterFirst?.status, .inProgress)
        XCTAssertEqual(afterFirst?.completedLessonsCount, 1)

        let afterSecond = LearningKnowledgeStore.toggleLesson(lesson2.id, in: course.id, defaults: defaults)
        XCTAssertEqual(afterSecond?.status, .completed)
        XCTAssertEqual(afterSecond?.completionFraction, 1.0)

        let entry = KnowledgeEntry(
            kind: .quote,
            title: "قاعدة التركيز",
            content: "الاستمرار أهم من الكثافة المؤقتة",
            sourcePage: 42,
            tags: ["إنتاجية"],
            linkedCourseID: course.id,
            linkedGoalID: goalID
        )
        LearningKnowledgeStore.upsertKnowledge(entry, defaults: defaults)

        let found = LearningKnowledgeStore.searchKnowledge(query: "الاستمرار", kind: .quote, goalID: goalID, defaults: defaults)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.id, entry.id)

        LearningKnowledgeStore.unlinkGoal(id: goalID, defaults: defaults)
        LearningKnowledgeStore.unlinkHabit(id: habitID, defaults: defaults)
        let unlinkedCourse = LearningKnowledgeStore.loadCourses(defaults: defaults).first
        XCTAssertNil(unlinkedCourse?.linkedGoalID)
        XCTAssertNil(unlinkedCourse?.linkedHabitID)
    }

    // MARK: - Phase 7: Unified Analytics & Weekly Review

    func testAnalyticsSnapshotAndWeeklyReview() throws {
        let defaults = makeDefaults("Phase7")
        let context = try makeInMemoryContext()
        let today = DayKey.today(calendar: .gregorian())

        let habit = Habit(name: "قراءة يومية")
        habit.createdDayKey = today.rawValue
        context.insert(habit)
        _ = ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "test", in: context, defaults: defaults)

        let task = DailyTask(title: "مراجعة التقرير", day: today.date())
        context.insert(task)
        _ = ActivityProgressEngine.toggleTask(task, in: context, defaults: defaults)

        let snapshot = AnalyticsCenterEngine.buildSnapshot(
            period: .week,
            habits: [habit],
            tasks: [task],
            goals: [],
            goalLinks: [],
            sleepLogs: [],
            financeTransactions: [],
            today: today,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.dayCount, 7)
        XCTAssertEqual(snapshot.tasksDone, 1)
        XCTAssertEqual(snapshot.habitCompletedLogs, 1)
        XCTAssertFalse(snapshot.suggestions.isEmpty)

        let review = WeeklyReviewEntry(
            periodKey: "2026-W50",
            periodTitle: "الأسبوع 50",
            energyRating: 4,
            wins: "إنجاز المهام الأساسية",
            challenges: "ضيق الوقت",
            nextFocus: "تثبيت النوم"
        )
        AnalyticsCenterEngine.saveReview(review, defaults: defaults)
        XCTAssertEqual(AnalyticsCenterEngine.loadReviews(defaults: defaults).first?.periodKey, "2026-W50")
    }

    // MARK: - Phase 8: Wellbeing, Focus & Sleep-Habit Patterns

    func testWellbeingFocusAndSleepHabitPatterns() throws {
        let defaults = makeDefaults("Phase8")
        let context = try makeInMemoryContext()
        let today = DayKey.today(calendar: .gregorian())

        _ = WellbeingIntelligenceEngine.recordFocusSession(
            title: "جلسة برمجة",
            durationMinutes: 45,
            defaults: defaults
        )
        XCTAssertEqual(WellbeingIntelligenceEngine.totalFocusMinutes(lastDays: 7, endingOn: today, defaults: defaults), 45)

        let habit = Habit(name: "تمرين صباحي")
        let d0 = today.adding(days: -5)
        habit.createdDayKey = d0.rawValue
        context.insert(habit)

        // 3 أيام منجزة بنوم 480 دقيقة، ويومان غير منجزين بنوم 360 دقيقة
        var sleepLogs: [SleepLog] = []
        for offset in 0..<5 {
            let dk = today.adding(days: -offset)
            let isDone = offset < 3
            if isDone {
                HabitLogService.insertLog(for: habit, on: dk, in: context)
            }
            let wake = dk.date().addingTimeInterval(7 * 3600)
            let minutes = isDone ? 480 : 360
            let bed = wake.addingTimeInterval(-TimeInterval(minutes * 60))
            let log = SleepLog(dayKey: dk.rawValue, bedtime: bed, wakeTime: wake, durationMinutes: minutes)
            sleepLogs.append(log)
        }

        let patterns = WellbeingIntelligenceEngine.sleepHabitPatterns(habits: [habit], sleepLogs: sleepLogs)
        XCTAssertEqual(patterns.count, 1)
        XCTAssertEqual(patterns.first?.deltaMinutes, 120)

        let insights = WellbeingIntelligenceEngine.generateInsights(habits: [habit], sleepLogs: sleepLogs, today: today, defaults: defaults)
        XCTAssertTrue(insights.contains { $0.id == "focus-7d" })
    }

    // MARK: - Phase 9: Finance Expansion & Collections

    func testFinanceExpansionAndCollectionsOrphanCleanup() throws {
        let defaults = makeDefaults("Phase9")
        let context = try makeInMemoryContext()
        let mainGoalID = UUID()
        let savingsGoalID = UUID()

        FinanceExpansionEngine.linkSavingsGoal(savingsGoalID, toMainGoal: mainGoalID, defaults: defaults)
        XCTAssertEqual(FinanceExpansionEngine.linkedMainGoalID(forSavingsGoal: savingsGoalID, defaults: defaults), mainGoalID)

        let converted = FinanceExpansionEngine.convert(amount: 100, from: "USD", to: "SAR", defaults: defaults)
        XCTAssertNotNil(converted)
        XCTAssertEqual(converted ?? 0, 375.0, accuracy: 0.01)

        let collection = PersonalCollection(title: "مراجع التصميم", kind: .links, linkedGoalID: mainGoalID)
        CollectionsStore.upsert(collection, defaults: defaults)
        CollectionsStore.addItem(CollectionAssetItem(title: "Apple HIG", urlString: "https://developer.apple.com"), to: collection.id, defaults: defaults)

        let loadedCollection = CollectionsStore.loadAll(defaults: defaults).first
        XCTAssertEqual(loadedCollection?.items.count, 1)

        // تنظيف المراجع اليتيمة عند حذف الهدف الرئيسي
        ActivityProgressEngine.cleanupOrphansForDeletedGoal(id: mainGoalID, defaults: defaults)
        XCTAssertNil(FinanceExpansionEngine.linkedMainGoalID(forSavingsGoal: savingsGoalID, defaults: defaults))
        XCTAssertNil(CollectionsStore.loadAll(defaults: defaults).first?.linkedGoalID)

        // التحقق من تنظيف العادة أيضاً
        let habitID = UUID()
        let course = LearningCourse(title: "دورة اختبار", linkedGoalID: mainGoalID, linkedHabitID: habitID)
        LearningKnowledgeStore.upsertCourse(course, defaults: defaults)
        ActivityProgressEngine.cleanupOrphansForDeletedHabit(id: habitID, in: context, defaults: defaults)
        XCTAssertNil(LearningKnowledgeStore.loadCourses(defaults: defaults).first?.linkedHabitID)
    }
}
