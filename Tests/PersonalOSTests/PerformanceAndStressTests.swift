import Foundation
import SwiftData
import XCTest
@testable import PersonalOS

@MainActor
final class PerformanceAndStressTests: XCTestCase {

    private func makeIsolatedContainer(inMemory: Bool = true, tempURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: AppSchemaV6.self)
        let config: ModelConfiguration
        if let tempURL {
            config = ModelConfiguration(schema: schema, url: tempURL, cloudKitDatabase: .none)
        } else {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: AppMigrationPlan.self, configurations: [config])
    }

    // MARK: - Rapid Typing, Arabic/English, Arabic-Indic Digits & Cancellable Parsing

    func testQuickEntryParserSupportsArabicEnglishAndArabicIndicDigits() {
        let fuelCat = FinanceCategorySnapshot(
            id: UUID(), key: "fuel", nameAr: "المواصلات والوقود", nameEn: "Transport & Fuel",
            kind: .expense, icon: "fuelpump", colorName: "orange",
            keywords: ["بنزين", "بترول", "petrol", "fuel"], isUncategorized: false
        )
        let freelanceCat = FinanceCategorySnapshot(
            id: UUID(), key: "freelance", nameAr: "عمل حر", nameEn: "Freelance",
            kind: .income, icon: "laptopcomputer", colorName: "indigo",
            keywords: ["عمل حر", "فريلانس", "freelance"], isUncategorized: false
        )

        let arParsed = FinanceQuickEntryParser.parse("بنزين ٥٠٠٠", categories: [fuelCat, freelanceCat])
        XCTAssertEqual(arParsed.type, .expense)
        XCTAssertEqual(arParsed.amount, 5000)
        XCTAssertEqual(arParsed.categorySuggestion.categoryKey, "fuel")

        let enParsed = FinanceQuickEntryParser.parse("Received 15000 from freelance work", categories: [fuelCat, freelanceCat])
        XCTAssertEqual(enParsed.type, .income)
        XCTAssertEqual(enParsed.amount, 15000)
        XCTAssertEqual(enParsed.categorySuggestion.categoryKey, "freelance")

        let transferParsed = FinanceQuickEntryParser.parse("تحويل ١٠٠٠٠ للادخار", categories: [fuelCat, freelanceCat])
        XCTAssertEqual(transferParsed.type, .transfer)
        XCTAssertEqual(transferParsed.amount, 10000)
    }

    func testStaleAsyncParseDoesNotOverwriteNewerInput() async {
        let cat = FinanceCategorySnapshot(
            id: UUID(), key: "food", nameAr: "الطعام", nameEn: "Food",
            kind: .expense, icon: "fork.knife", colorName: "green",
            keywords: ["غداء", "lunch"], isUncategorized: false
        )
        let inputs = ["غ", "غد", "غدا", "غداء", "غداء 250"]
        var latestVisibleInput = ""
        var acceptedParsedTitle = ""

        for text in inputs {
            latestVisibleInput = text
            let task = Task { () -> (String, ParsedQuickTransaction)? in
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled else { return nil }
                return (text, FinanceQuickEntryParser.parse(text, categories: [cat]))
            }
            if text != inputs.last {
                task.cancel()
            } else if let result = await task.value, result.0 == latestVisibleInput {
                acceptedParsedTitle = result.1.cleanTitle
            }
        }

        XCTAssertEqual(latestVisibleInput, "غداء 250")
        XCTAssertEqual(acceptedParsedTitle, "غداء")
    }

    // MARK: - Finance Integrity: Transfers, Savings, Variable Income & Boundaries

    func testTransfersAndSavingsTransfersExcludedFromIncomeAndExpenses() {
        let now = Date()
        let month = FinanceMonthKey.from(date: now)
        let savingsAccountID = UUID()
        let checkingAccountID = UUID()
        let incomeCat = FinanceCategorySnapshot(
            id: UUID(), key: "freelance", nameAr: "عمل حر", nameEn: "Freelance",
            kind: .income, icon: "laptopcomputer", colorName: "indigo", keywords: [], isUncategorized: false
        )
        let expenseCat = FinanceCategorySnapshot(
            id: UUID(), key: "food", nameAr: "الطعام", nameEn: "Food",
            kind: .expense, icon: "fork.knife", colorName: "green", keywords: [], isUncategorized: false
        )

        let txs: [FinanceTransactionSnapshot] = [
            FinanceTransactionSnapshot(
                id: UUID(), type: .income, status: .confirmed, amount: 10000, date: now,
                dayKey: DayKey(date: now).rawValue, title: "مشروع", categoryID: incomeCat.id,
                subcategoryName: "", accountID: checkingAccountID, targetAccountID: nil,
                workType: "عمل حر", jobsCount: 1, hoursWorked: 5
            ),
            FinanceTransactionSnapshot(
                id: UUID(), type: .income, status: .expected, amount: 4000, date: now,
                dayKey: DayKey(date: now).rawValue, title: "متوقع", categoryID: incomeCat.id,
                subcategoryName: "", accountID: checkingAccountID, targetAccountID: nil,
                workType: "", jobsCount: nil, hoursWorked: nil
            ),
            FinanceTransactionSnapshot(
                id: UUID(), type: .expense, status: .confirmed, amount: 1500, date: now,
                dayKey: DayKey(date: now).rawValue, title: "غداء", categoryID: expenseCat.id,
                subcategoryName: "", accountID: checkingAccountID, targetAccountID: nil,
                workType: "", jobsCount: nil, hoursWorked: nil
            ),
            FinanceTransactionSnapshot(
                id: UUID(), type: .transfer, status: .confirmed, amount: 3000, date: now,
                dayKey: DayKey(date: now).rawValue, title: "تحويل للادخار", categoryID: nil,
                subcategoryName: "", accountID: checkingAccountID, targetAccountID: savingsAccountID,
                workType: "", jobsCount: nil, hoursWorked: nil
            )
        ]

        let summary = FinanceAnalyticsEngine.summarizeMonth(
            month, transactions: txs, categories: [incomeCat, expenseCat],
            savingsAccountIDs: [savingsAccountID], now: now
        )

        XCTAssertEqual(summary.confirmedIncome, 10000)
        XCTAssertEqual(summary.expectedIncome, 4000)
        XCTAssertEqual(summary.totalExpenses, 1500)
        XCTAssertEqual(summary.netCashFlow, 8500)
        XCTAssertEqual(summary.totalTransfers, 3000)
        XCTAssertEqual(summary.savingsTransfers, 3000)
    }

    // MARK: - Persistence, Rapid Saves & Restart Recovery (Isolated Temp SQLite)

    func testRapidSavesAndSQLiteRestartPersistence() throws {
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("PersonalOS_Stress_\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        do {
            let container = try makeIsolatedContainer(inMemory: false, tempURL: tempURL)
            let context = container.mainContext
            for i in 0..<250 {
                let habit = Habit(name: "عادة \(i)")
                context.insert(habit)
                habit.seedInitialSchedulePeriod(in: context)
                if i % 2 == 0 {
                    habit.toggle(in: context)
                }
            }
            try context.save()
        }

        let reopened = try makeIsolatedContainer(inMemory: false, tempURL: tempURL)
        let fetched = try reopened.mainContext.fetch(FetchDescriptor<Habit>())
        XCTAssertEqual(fetched.count, 250)
        XCTAssertEqual(fetched.filter { $0.isCompleted() }.count, 125)
    }

    // MARK: - Performance & Stress Tests (1,000 - 10,000 records)

    func testFinanceAnalyticsPerformanceWith5000Transactions() {
        let cat = FinanceCategorySnapshot(
            id: UUID(), key: "food", nameAr: "الطعام", nameEn: "Food",
            kind: .expense, icon: "fork.knife", colorName: "green", keywords: ["غداء"], isUncategorized: false
        )
        let now = Date()
        let month = FinanceMonthKey.from(date: now)
        let txs: [FinanceTransactionSnapshot] = (0..<5000).map { (i: Int) -> FinanceTransactionSnapshot in
            let txType: FinanceTransactionType = (i % 4 == 0) ? .income : .expense
            let amount = Double((i % 50 + 1) * 20)
            let txDate = now.addingTimeInterval(Double(-i * 1800))
            let dayKey = DayKey(date: txDate).rawValue
            return FinanceTransactionSnapshot(
                id: UUID(),
                type: txType,
                status: .confirmed,
                amount: amount,
                date: txDate,
                dayKey: dayKey,
                title: "بند \(i)",
                categoryID: cat.id,
                subcategoryName: "",
                accountID: nil,
                targetAccountID: nil,
                workType: "",
                jobsCount: nil,
                hoursWorked: nil
            )
        }

        measure(metrics: [XCTClockMetric(), XCTMemoryMetric()]) {
            _ = FinanceAnalyticsEngine.summarizeMonth(month, transactions: txs, categories: [cat], now: now)
        }
    }

    func testQuickEntryParserTypingBurstPerformance() {
        let cat = FinanceCategorySnapshot(
            id: UUID(), key: "fuel", nameAr: "وقود", nameEn: "Fuel",
            kind: .expense, icon: "fuelpump", colorName: "orange", keywords: ["بنزين", "petrol"], isUncategorized: false
        )
        let inputs = ["ب", "بن", "بنز", "بنزي", "بنزين", "بنزين ٥٠", "بنزين ٥٠٠", "بنزين ٥٠٠٠"]

        measure(metrics: [XCTClockMetric()]) {
            for input in inputs {
                _ = FinanceQuickEntryParser.parse(input, categories: [cat])
            }
        }
    }
}
