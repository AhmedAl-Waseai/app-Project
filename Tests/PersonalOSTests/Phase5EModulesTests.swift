import XCTest
@testable import PersonalOS

@MainActor
final class Phase5EModulesTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suiteName = "Phase5E.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    func testAnalyticsEmptyDataAndReflectionReasonAggregation() {
        let defaults = makeDefaults("Analytics")
        let today = DayKey(rawValue: "2026-12-11") ?? DayKey.today(calendar: .gregorian())

        let snapshot = AnalyticsCenterEngine.buildSnapshot(
            period: .week,
            habits: [],
            tasks: [],
            goals: [],
            goalLinks: [],
            sleepLogs: [],
            financeTransactions: [],
            today: today,
            defaults: defaults
        )

        XCTAssertEqual(snapshot.habitExpectedOpportunities, 0)
        XCTAssertEqual(snapshot.tasksTotal, 0)
        XCTAssertNil(snapshot.averageSleepMinutes)

        let taskID = UUID()
        ExecutionReflectionStore.record(
            entityID: taskID,
            domain: .task,
            dayKey: today.rawValue,
            state: .deferred,
            presetReasons: [.noTime, .scheduleConflict],
            note: "تعارض مع اجتماع",
            defaults: defaults
        )
        let freq = ExecutionReflectionStore.reasonFrequency(withinDays: 7, asOf: today, defaults: defaults)
        XCTAssertEqual(freq.count, 2)
        XCTAssertTrue(freq.contains(where: { $0.reason == .noTime && $0.count == 1 }))
        XCTAssertTrue(freq.contains(where: { $0.reason == .scheduleConflict && $0.count == 1 }))
    }

    func testLibraryBookDeletionCascadesReadingSessions() {
        let defaults = makeDefaults("LibraryCascade")
        let book = LibraryBook(title: "العادات الذرية", author: "جيمس كلير", totalPages: 300)
        LibraryPersistence.upsertBook(book, defaults: defaults)

        let session = ReadingSessionRecord(
            bookID: book.id,
            dayKey: "2026-12-11",
            durationSeconds: 900,
            pagesRead: 15
        )
        LibraryPersistence.recordSession(session, defaults: defaults)
        XCTAssertEqual(LibraryPersistence.sessions(for: book.id, defaults: defaults).count, 1)

        LibraryPersistence.deleteBookRecord(id: book.id, defaults: defaults)
        XCTAssertNil(LibraryPersistence.book(for: book.id, defaults: defaults))
        XCTAssertTrue(LibraryPersistence.sessions(for: book.id, defaults: defaults).isEmpty)
    }

    func testFinanceLowConfidenceCategorizationFlagsUserReview() {
        let uncategorized = FinanceCategorySnapshot(
            id: UUID(),
            key: "uncategorized",
            nameAr: "غير مصنف",
            nameEn: "Uncategorized",
            kind: .expense,
            icon: "questionmark.circle",
            colorName: "gray",
            keywords: [],
            isUncategorized: true
        )
        let groceries = FinanceCategorySnapshot(
            id: UUID(),
            key: "groceries",
            nameAr: "بقالة",
            nameEn: "Groceries",
            kind: .expense,
            icon: "cart.fill",
            colorName: "green",
            keywords: ["بقالة", "سوبرماركت"],
            isUncategorized: false
        )

        let ambiguous = FinanceCategorizationEngine.suggestCategory(
            description: "مبلغ غير واضح XYZ",
            type: .expense,
            categories: [uncategorized, groceries]
        )
        XCTAssertEqual(ambiguous.confidence, .low)
        XCTAssertTrue(ambiguous.needsUserReview)

        let matched = FinanceCategorizationEngine.suggestCategory(
            description: "شراء من بقالة الحي",
            type: .expense,
            categories: [uncategorized, groceries]
        )
        XCTAssertEqual(matched.categoryID, groceries.id)
        XCTAssertFalse(matched.needsUserReview)
    }

    func testSleepSummaryHandlesEmptyLogsGracefully() {
        let summary = SleepAnalyticsService.summarize(logs: [], schedules: [])
        XCTAssertNil(summary.lastNight)
        XCTAssertNil(summary.weeklyAverageMinutes)
        XCTAssertNil(summary.overallConsistencyPercent)
    }
}
