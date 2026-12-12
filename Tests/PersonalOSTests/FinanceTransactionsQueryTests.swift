import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class FinanceTransactionsQueryTests: XCTestCase {

    private var containers: [ModelContainer] = []
    private let calendar = Calendar.gregorian(timeZone: TimeZone(secondsFromGMT: 0)!)

    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
    }

    private var thisMonthDay: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
    }

    private var lastMonthDay: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!
    }

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeContext() -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return container.mainContext
    }

    private func makeFilter() -> FinanceTransactionsFilter {
        FinanceTransactionsFilter(now: now, calendar: calendar)
    }

    private func makeQuery(
        _ filter: FinanceTransactionsFilter,
        categories: [FinanceCategory] = []
    ) -> FinanceTransactionsQuery {
        FinanceTransactionsQuery(filter: filter, categories: categories, now: now, calendar: calendar)
    }

    private func makeCategory(
        key: String,
        nameAr: String,
        nameEn: String,
        kind: FinanceTransactionType = .expense,
        isSystem: Bool = false,
        isUncategorized: Bool = false
    ) -> FinanceCategory {
        FinanceCategory(
            key: key,
            nameAr: nameAr,
            nameEn: nameEn,
            kind: kind,
            isSystem: isSystem,
            isUncategorized: isUncategorized
        )
    }

    @discardableResult
    private func makeTransaction(
        _ context: ModelContext,
        type: FinanceTransactionType,
        status: FinanceConfirmationStatus = .confirmed,
        amount: Double,
        date: Date,
        title: String,
        notes: String = "",
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        createdAt: Date? = nil
    ) -> FinanceTransaction {
        let transaction = FinanceTransaction(
            type: type,
            status: status,
            amount: amount,
            date: date,
            dayKey: DayKey(date: date, calendar: calendar).rawValue,
            title: title,
            notes: notes,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            createdAt: createdAt ?? date
        )
        context.insert(transaction)
        return transaction
    }

    private func summary(
        _ query: FinanceTransactionsQuery,
        in context: ModelContext
    ) throws -> FinanceTransactionsResultSummary {
        try query.summary(in: context)
    }

    // MARK: - Pagination

    func testPaginationDoesNotRepeatOrDropAndKeepsStableOrder() throws {
        let context = makeContext()
        let base = thisMonthDay.addingTimeInterval(-10_000)
        for index in 0..<120 {
            makeTransaction(
                context,
                type: .expense,
                amount: 10,
                date: thisMonthDay,
                title: "T\(index)",
                createdAt: base.addingTimeInterval(Double(index))
            )
        }
        try context.save()

        let query = makeQuery(makeFilter())
        let first = try query.fetchPage(in: context, from: 0, limit: 50)
        let second = try query.fetchPage(in: context, from: first.nextOffset, limit: 50)
        let third = try query.fetchPage(in: context, from: second.nextOffset, limit: 50)

        XCTAssertEqual(first.items.count, 50)
        XCTAssertEqual(second.items.count, 50)
        XCTAssertEqual(third.items.count, 20)
        XCTAssertTrue(third.isExhausted)

        let allIDs = first.items.map(\.id) + second.items.map(\.id) + third.items.map(\.id)
        XCTAssertEqual(Set(allIDs).count, 120)
        XCTAssertEqual(Set(allIDs).count, allIDs.count)

        XCTAssertEqual(first.items.first?.title, "T119")
        XCTAssertEqual(second.items.first?.title, "T69")
        XCTAssertEqual(third.items.first?.title, "T19")

        let dates = first.items.map(\.createdAt)
        XCTAssertEqual(dates, dates.sorted(by: >))
        XCTAssertGreaterThan(first.items.last!.createdAt, second.items.first!.createdAt)
        XCTAssertGreaterThan(second.items.last!.createdAt, third.items.first!.createdAt)
    }

    // MARK: - Filters

    func testEachFilterAlone() throws {
        let context = makeContext()
        let food = makeCategory(key: "food", nameAr: "طعام", nameEn: "Food")
        let salary = makeCategory(key: "salary", nameAr: "راتب", nameEn: "Salary", kind: .income)
        context.insert(food)
        context.insert(salary)

        let accountA = UUID()
        let accountB = UUID()

        makeTransaction(context, type: .expense, amount: 100, date: thisMonthDay, title: "Groceries", notes: "weekly", categoryID: food.id, accountID: accountA)
        makeTransaction(context, type: .income, amount: 1000, date: thisMonthDay, title: "Salary", categoryID: salary.id, accountID: accountA)
        makeTransaction(context, type: .transfer, amount: 200, date: thisMonthDay, title: "Move to savings", accountID: accountA, targetAccountID: accountB)
        makeTransaction(context, type: .expense, amount: 50, date: lastMonthDay, title: "Groceries", categoryID: food.id, accountID: accountB)
        makeTransaction(context, type: .expense, status: .expected, amount: 70, date: thisMonthDay, title: "Groceries", notes: "expected", categoryID: food.id, accountID: accountA)
        try context.save()

        var filter = makeFilter()
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 4)

        filter.dateRange = .lastMonth
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 1)

        filter.dateRange = .lastThreeMonths
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 5)

        filter.accountID = accountB
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 2)

        filter.accountID = accountA
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 4)

        filter.accountID = nil
        filter.categoryIDs = [food.id]
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 3)

        filter.categoryIDs = []
        filter.types = [.expense]
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 3)

        filter.types = []
        filter.statuses = [.expected]
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 1)
    }

    func testCombinedFilters() throws {
        let context = makeContext()
        let food = makeCategory(key: "food", nameAr: "طعام", nameEn: "Food")
        context.insert(food)
        let accountA = UUID()
        let accountB = UUID()

        makeTransaction(context, type: .expense, amount: 100, date: thisMonthDay, title: "Groceries", notes: "weekly", categoryID: food.id, accountID: accountA)
        makeTransaction(context, type: .expense, amount: 50, date: lastMonthDay, title: "Groceries", categoryID: food.id, accountID: accountB)
        makeTransaction(context, type: .expense, status: .expected, amount: 70, date: thisMonthDay, title: "Groceries", categoryID: food.id, accountID: accountA)
        makeTransaction(context, type: .income, amount: 900, date: thisMonthDay, title: "Bonus", accountID: accountA)
        try context.save()

        var filter = makeFilter()
        filter.dateRange = .lastThreeMonths
        filter.accountID = accountA
        filter.types = [.expense]
        filter.statuses = [.confirmed]
        filter.categoryIDs = [food.id]
        filter.searchText = "grocer"

        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 1)

        filter.searchText = "groceries"
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 1)

        filter.statuses = [.expected]
        filter.searchText = ""
        XCTAssertEqual(try summary(makeQuery(filter), in: context).totalCount, 1)
    }

    // MARK: - Search

    func testSearchMatchesTitleNotesAndCategoryNamesInArabicAndEnglish() throws {
        let context = makeContext()
        let coffee = makeCategory(key: "coffee", nameAr: "قهوة", nameEn: "Coffee")
        context.insert(coffee)

        makeTransaction(context, type: .expense, amount: 15, date: thisMonthDay, title: "شراء قهوة", notes: "")
        makeTransaction(context, type: .expense, amount: 20, date: thisMonthDay, title: "Late Latte", notes: "Morning boost", categoryID: coffee.id)
        makeTransaction(context, type: .expense, amount: 25, date: thisMonthDay, title: "Other", categoryID: coffee.id)
        try context.save()

        var filter = makeFilter()

        filter.searchText = "قهوه"
        XCTAssertEqual(try summary(makeQuery(filter, categories: [coffee]), in: context).totalCount, 3)

        filter.searchText = "coffee"
        XCTAssertEqual(try summary(makeQuery(filter, categories: [coffee]), in: context).totalCount, 2)

        filter.searchText = "LATTE"
        XCTAssertEqual(try summary(makeQuery(filter, categories: [coffee]), in: context).totalCount, 1)

        filter.searchText = "boost"
        XCTAssertEqual(try summary(makeQuery(filter, categories: [coffee]), in: context).totalCount, 1)

        filter.searchText = "لاتيه"
        XCTAssertEqual(try summary(makeQuery(filter, categories: [coffee]), in: context).totalCount, 0)
    }

    // MARK: - Summary

    func testSummaryCoversAllMatchingResultsNotOnlyLoadedPage() throws {
        let context = makeContext()
        for index in 0..<120 {
            makeTransaction(
                context,
                type: .expense,
                amount: 10,
                date: thisMonthDay,
                title: "Expense \(index)",
                createdAt: thisMonthDay.addingTimeInterval(Double(index))
            )
        }
        for index in 0..<5 {
            makeTransaction(context, type: .expense, status: .expected, amount: 7, date: thisMonthDay, title: "Expected \(index)")
        }
        makeTransaction(context, type: .income, amount: 500, date: thisMonthDay, title: "Income 1")
        makeTransaction(context, type: .income, amount: 500, date: thisMonthDay, title: "Income 2")
        makeTransaction(context, type: .transfer, amount: 100, date: thisMonthDay, title: "Transfer")
        try context.save()

        let query = makeQuery(makeFilter())
        let page = try query.fetchPage(in: context, from: 0, limit: 50)
        XCTAssertEqual(page.items.count, 50)

        let result = try query.summary(in: context)
        XCTAssertEqual(result.totalCount, 128)
        XCTAssertEqual(result.confirmedIncome, 1000)
        XCTAssertEqual(result.confirmedExpense, 1200)
        XCTAssertEqual(result.expectedExpense, 35)
        XCTAssertEqual(result.expectedIncome, 0)
        XCTAssertEqual(result.transferCount, 1)
        XCTAssertEqual(result.netConfirmed, -200)
    }

    // MARK: - Day grouping

    func testDaySpanningTwoPagesHasOneHeaderAndCorrectTotal() throws {
        let context = makeContext()
        let dayKey = DayKey(date: thisMonthDay, calendar: calendar).rawValue

        for index in 0..<60 {
            makeTransaction(
                context,
                type: .expense,
                amount: 10,
                date: thisMonthDay,
                title: "D\(index)",
                createdAt: thisMonthDay.addingTimeInterval(Double(index))
            )
        }
        try context.save()

        let query = makeQuery(makeFilter())
        let first = try query.fetchPage(in: context, from: 0, limit: 50)
        let second = try query.fetchPage(in: context, from: first.nextOffset, limit: 50)
        XCTAssertEqual(first.items.count, 50)
        XCTAssertEqual(second.items.count, 10)
        XCTAssertTrue(second.isExhausted)

        let aggregates = try query.dayAggregates(for: [dayKey], in: context)
        let sections = FinanceTransactionsQuery.groupByDay(
            first.items + second.items,
            aggregates: aggregates,
            calendar: calendar
        )

        XCTAssertEqual(sections.count, 1)
        XCTAssertEqual(sections.first?.transactions.count, 60)
        XCTAssertEqual(sections.first?.aggregate?.confirmedExpense, 600)
    }

    // MARK: - Confirm and undo

    func testConfirmingLegacyTransactionThenUndoRestoresStatusByID() throws {
        let context = makeContext()
        let transaction = makeTransaction(
            context,
            type: .expense,
            status: .expected,
            amount: 30,
            date: thisMonthDay,
            title: "Old bill"
        )
        try context.save()
        let transactionID = transaction.id

        let snapshot = FinanceDeletionService.confirmTransaction(transaction, in: context)
        XCTAssertEqual(transaction.status, .confirmed)

        let restored = try context.fetch(FetchDescriptor<FinanceTransaction>()).first { $0.id == transactionID }
        XCTAssertEqual(restored?.status, .confirmed)

        try FinanceDeletionService.restoreTransactionStatus(snapshot, in: context)
        XCTAssertEqual(restored?.status, .expected)
        XCTAssertEqual(restored?.statusRaw, FinanceConfirmationStatus.expected.rawValue)
    }

    // MARK: - Performance

    func testFirstPageAndSummaryStayFastWithFiveThousandTransactions() throws {
        let context = makeContext()
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
        let base = thisMonthDay.addingTimeInterval(-100_000)

        for index in 0..<5_000 {
            let monthsBack = index % 24
            let date = calendar.date(byAdding: .month, value: -monthsBack, to: monthStart)!
                .addingTimeInterval(5 * 86_400)
            makeTransaction(
                context,
                type: .expense,
                amount: 10,
                date: date,
                title: "Bulk \(index)",
                createdAt: base.addingTimeInterval(Double(index))
            )
        }
        try context.save()

        let query = makeQuery(makeFilter())
        let start = CFAbsoluteTimeGetCurrent()
        let page = try query.fetchPage(in: context, from: 0, limit: 50)
        let result = try query.summary(in: context)
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        print("F2_PERF firstPage+summary=\(String(format: "%.3f", elapsed))s page=\(page.items.count) matched=\(result.totalCount)")

        XCTAssertEqual(page.items.count, 50)
        XCTAssertLessThan(result.totalCount, 1_000)
        XCTAssertLessThan(elapsed, 3.0)
    }
}
