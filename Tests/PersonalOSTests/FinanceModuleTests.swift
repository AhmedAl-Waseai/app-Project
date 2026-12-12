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

    func testTransfersExcludedFromIncomeAndExpenses() {        let cal = Calendar.gregorian()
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

    // MARK: - F1-0: confirmed-only balance rule

    private func makeSnapshot(
        type: FinanceTransactionType,
        status: FinanceConfirmationStatus,
        amount: Double,
        date: Date,
        accountID: UUID?,
        targetAccountID: UUID? = nil,
        title: String = "Test"
    ) -> FinanceTransactionSnapshot {
        FinanceTransactionSnapshot(
            id: UUID(),
            type: type,
            status: status,
            amount: amount,
            date: date,
            dayKey: DayKey(date: date).rawValue,
            title: title,
            categoryID: nil,
            subcategoryName: "",
            accountID: accountID,
            targetAccountID: targetAccountID,
            workType: "",
            jobsCount: nil,
            hoursWorked: nil
        )
    }

    func testExpectedExpenseDoesNotReduceBalanceUntilConfirmed() {
        let account = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 1000)
        let date = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 5))!

        let tx = FinanceTransaction(type: .expense, status: .expected, amount: 250, date: date, title: "Expected bill", accountID: account.id)
        XCTAssertEqual(FinanceStoreService.currentBalance(for: account, transactions: [tx]), 1000)

        tx.status = .confirmed
        XCTAssertEqual(FinanceStoreService.currentBalance(for: account, transactions: [tx]), 750)
    }

    func testExpectedTransferDoesNotMoveEitherAccount() {
        let source = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 1000)
        let target = FinanceAccount(name: "Bank", kind: .bank, initialBalance: 500)
        let date = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 5))!
        let tx = FinanceTransaction(
            type: .transfer, status: .expected, amount: 200, date: date, title: "Expected transfer",
            accountID: source.id, targetAccountID: target.id
        )

        XCTAssertEqual(FinanceStoreService.currentBalance(for: source, transactions: [tx]), 1000)
        XCTAssertEqual(FinanceStoreService.currentBalance(for: target, transactions: [tx]), 500)

        tx.status = .confirmed
        XCTAssertEqual(FinanceStoreService.currentBalance(for: source, transactions: [tx]), 800)
        XCTAssertEqual(FinanceStoreService.currentBalance(for: target, transactions: [tx]), 700)
    }

    func testExpectedIncomeDoesNotAddToBalance() {
        let account = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 0)
        let date = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 5))!
        let tx = FinanceTransaction(type: .income, status: .expected, amount: 3000, date: date, title: "Invoice", accountID: account.id)

        XCTAssertEqual(FinanceStoreService.currentBalance(for: account, transactions: [tx]), 0)
        tx.status = .confirmed
        XCTAssertEqual(FinanceStoreService.currentBalance(for: account, transactions: [tx]), 3000)
    }

    func testTotalExpensesExcludesUnconfirmedExpenses() {
        let cal = Calendar.gregorian()
        let month = FinanceMonthKey(year: 2026, month: 12)
        let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
        let accountID = UUID()

        let txs = [
            makeSnapshot(type: .expense, status: .confirmed, amount: 700, date: date, accountID: accountID),
            makeSnapshot(type: .expense, status: .expected, amount: 200, date: date, accountID: accountID),
            makeSnapshot(type: .expense, status: .estimated, amount: 100, date: date, accountID: accountID),
            makeSnapshot(type: .income, status: .expected, amount: 5000, date: date, accountID: accountID)
        ]

        let summary = FinanceAnalyticsEngine.summarizeMonth(
            month,
            transactions: txs,
            categories: makeTestCategories(),
            now: date,
            calendar: cal
        )

        XCTAssertEqual(summary.totalExpenses, 700)
        XCTAssertEqual(summary.expectedExpenses, 200)
        XCTAssertEqual(summary.expectedIncome, 5000)
        XCTAssertEqual(summary.netCashFlow, -700)
    }

    func testConfirmedTransactionsKeepPreviousTotals() {
        let cal = Calendar.gregorian()
        let month = FinanceMonthKey(year: 2026, month: 12)
        let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
        let accountID = UUID()
        let savingsID = UUID()

        let txs = [
            makeSnapshot(type: .income, status: .confirmed, amount: 10000, date: date, accountID: accountID),
            makeSnapshot(type: .expense, status: .confirmed, amount: 1500, date: date, accountID: accountID),
            makeSnapshot(type: .transfer, status: .confirmed, amount: 3000, date: date, accountID: accountID, targetAccountID: savingsID)
        ]

        let summary = FinanceAnalyticsEngine.summarizeMonth(
            month,
            transactions: txs,
            categories: makeTestCategories(),
            savingsAccountIDs: [savingsID],
            now: date,
            calendar: cal
        )

        XCTAssertEqual(summary.confirmedIncome, 10000)
        XCTAssertEqual(summary.totalExpenses, 1500)
        XCTAssertEqual(summary.netCashFlow, 8500)
        XCTAssertEqual(summary.totalTransfers, 3000)
        XCTAssertEqual(summary.savingsTransfers, 3000)
        XCTAssertEqual(summary.expectedExpenses, 0)
    }

    func testDailySpendableBudgetUsesConfirmedBalanceOnly() {
        let account = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 1000)
        let date = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        let expectedTx = FinanceTransaction(type: .expense, status: .expected, amount: 400, date: date, title: "Expected", accountID: account.id)
        let confirmedTx = FinanceTransaction(type: .expense, status: .confirmed, amount: 100, date: date, title: "Confirmed", accountID: account.id)

        let balance = FinanceStoreService.currentBalance(for: account, transactions: [expectedTx, confirmedTx])
        let budget = FinanceAnalyticsEngine.dailySpendableBudget(
            liquidBalance: balance,
            unpaidObligations: 0,
            now: date,
            calendar: .gregorian()
        )

        XCTAssertEqual(balance, 900)
        XCTAssertEqual(budget.availableTotal, 900)
    }
}
