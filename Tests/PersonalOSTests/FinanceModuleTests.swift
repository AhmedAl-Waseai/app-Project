import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class FinanceModuleTests: XCTestCase {

    private func makeTestCategories() -> [FinanceCategorySnapshot] {
        FinanceStoreService.defaultCategories().map(\.snapshot)
    }

    func testVariableDailyIncomeAndZeroWorkDays() {
        let cal = Calendar.gregorian()
        let month = FinanceMonthKey(year: 2026, month: 12)
        let d1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 18))!
        let d2 = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 18))!
        let d4 = cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 18))!

        let txs = [
            FinanceTransactionSnapshot(id: UUID(), type: .income, status: .confirmed, amount: 15000, date: d1, dayKey: "2026-12-01", title: "Busy workday", categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil, workType: "Sales", jobsCount: 6, hoursWorked: 9),
            FinanceTransactionSnapshot(id: UUID(), type: .income, status: .confirmed, amount: 8000, date: d2, dayKey: "2026-12-02", title: "Normal workday", categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil, workType: "Sales", jobsCount: 3, hoursWorked: 6),
            FinanceTransactionSnapshot(id: UUID(), type: .income, status: .confirmed, amount: 20000, date: d4, dayKey: "2026-12-04", title: "Busy workday", categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil, workType: "Freelance", jobsCount: 8, hoursWorked: 10),
            FinanceTransactionSnapshot(id: UUID(), type: .income, status: .expected, amount: 10000, date: d4, dayKey: "2026-12-04", title: "Pending client invoice", categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil, workType: "Freelance", jobsCount: nil, hoursWorked: nil),
        ]

        let statuses = [
            FinanceDayStatusSnapshot(dayKey: "2026-12-03", status: .noWork)
        ]

        let summary = FinanceAnalyticsEngine.summarizeMonth(
            month,
            transactions: txs,
            categories: makeTestCategories(),
            dayStatuses: statuses,
            incomePattern: .variableDaily,
            now: d4,
            calendar: cal
        )

        XCTAssertEqual(summary.confirmedIncome, 43000)
        XCTAssertEqual(summary.expectedIncome, 10000)
        XCTAssertEqual(summary.earningDaysCount, 3)
        XCTAssertEqual(summary.noWorkOrZeroDaysCount, 1)
        XCTAssertEqual(summary.highestEarningDay?.dayKey, "2026-12-04")
        XCTAssertEqual(summary.lowestEarningDay?.dayKey, "2026-12-02")
    }

    func testArabicAndEnglishSmartCategorizationAndQuickEntry() {
        let cats = makeTestCategories()

        let petrol = FinanceQuickEntryParser.parse("Petrol 5000", categories: cats)
        XCTAssertEqual(petrol.type, .expense)
        XCTAssertEqual(petrol.amount, 5000)
        XCTAssertEqual(petrol.categorySuggestion.categoryKey, "transport_fuel")

        let arabicFuel = FinanceQuickEntryParser.parse("بنزين ٥٠٠٠", categories: cats)
        XCTAssertEqual(arabicFuel.type, .expense)
        XCTAssertEqual(arabicFuel.amount, 5000)
        XCTAssertEqual(arabicFuel.categorySuggestion.categoryKey, "transport_fuel")

        let freelance = FinanceQuickEntryParser.parse("Received 15000 from freelance work", categories: cats)
        XCTAssertEqual(freelance.type, .income)
        XCTAssertEqual(freelance.amount, 15000)
        XCTAssertEqual(freelance.categorySuggestion.categoryKey, "freelance")
    }

    func testLearnedRuleOverridesDefaultCategorization() {
        let cats = makeTestCategories()
        let groceries = cats.first(where: { $0.key == "groceries" })!
        let rule = FinanceRuleSnapshot(
            normalizedKeyword: FinanceCategorizationEngine.normalizeText("متجر السعادة"),
            categoryID: groceries.id,
            transactionType: .expense,
            hitCount: 2
        )

        let suggestion = FinanceCategorizationEngine.suggestCategory(
            description: "متجر السعادة",
            type: .expense,
            categories: cats,
            learnedRules: [rule]
        )
        XCTAssertEqual(suggestion.categoryID, groceries.id)
        XCTAssertTrue(suggestion.isLearnedRule)
        XCTAssertEqual(suggestion.confidence, .high)
    }

    func testTransfersExcludedFromIncomeAndExpenses() {
        let cal = Calendar.gregorian()
        let month = FinanceMonthKey(year: 2026, month: 12)
        let d1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
        let cashID = UUID()
        let savingsID = UUID()

        let txs = [
            FinanceTransactionSnapshot(id: UUID(), type: .income, status: .confirmed, amount: 50000, date: d1, dayKey: "2026-12-01", title: "Salary", categoryID: nil, subcategoryName: "", accountID: cashID, targetAccountID: nil, workType: "Salary", jobsCount: nil, hoursWorked: nil),
            FinanceTransactionSnapshot(id: UUID(), type: .expense, status: .confirmed, amount: 12000, date: d1, dayKey: "2026-12-01", title: "Rent", categoryID: nil, subcategoryName: "", accountID: cashID, targetAccountID: nil, workType: "", jobsCount: nil, hoursWorked: nil),
            FinanceTransactionSnapshot(id: UUID(), type: .transfer, status: .confirmed, amount: 10000, date: d1, dayKey: "2026-12-01", title: "Savings transfer", categoryID: nil, subcategoryName: "", accountID: cashID, targetAccountID: savingsID, workType: "", jobsCount: nil, hoursWorked: nil),
        ]

        let summary = FinanceAnalyticsEngine.summarizeMonth(
            month,
            transactions: txs,
            categories: makeTestCategories(),
            savingsAccountIDs: [savingsID],
            incomePattern: .mixed,
            now: d1,
            calendar: cal
        )

        XCTAssertEqual(summary.confirmedIncome, 50000)
        XCTAssertEqual(summary.totalExpenses, 12000)
        XCTAssertEqual(summary.netCashFlow, 38000)
        XCTAssertEqual(summary.totalTransfers, 10000)
        XCTAssertEqual(summary.savingsTransfers, 10000)
    }
}
