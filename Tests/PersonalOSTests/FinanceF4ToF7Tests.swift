import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class FinanceF4ToF7Tests: XCTestCase {

    private var containers: [ModelContainer] = []
    private let calendar = Calendar.gregorian(timeZone: TimeZone(secondsFromGMT: 0)!)

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeContext() -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return container.mainContext
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    // MARK: - F4: Recurring Transactions

    func testRecurringGenerationIsIdempotentAndRespectsConfirmationFlag() throws {
        let context = makeContext()
        let account = FinanceAccount(name: "Bank", kind: .bank, initialBalance: 1_000)
        context.insert(account)

        let autoRule = FinanceRecurringRule(
            title: "Internet",
            amount: 50,
            type: .expense,
            accountID: account.id,
            frequency: .monthly,
            anchorDay: 1,
            startDate: date(2026, 12, 1),
            requiresConfirmation: false
        )
        let manualRule = FinanceRecurringRule(
            title: "Freelance Retainer",
            amount: 300,
            type: .income,
            accountID: account.id,
            frequency: .monthly,
            anchorDay: 5,
            startDate: date(2026, 12, 5),
            requiresConfirmation: true
        )
        context.insert(autoRule)
        context.insert(manualRule)
        try context.save()

        let now = date(2026, 12, 10)
        let first = FinanceRecurringService.generateDueTransactions(in: context, upTo: now, calendar: calendar)
        XCTAssertEqual(first.generatedCount, 2)
        XCTAssertFalse(first.wasCapped)

        // Idempotent second run on same date creates nothing new
        let second = FinanceRecurringService.generateDueTransactions(in: context, upTo: now, calendar: calendar)
        XCTAssertEqual(second.generatedCount, 0)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        XCTAssertEqual(txs.count, 2)

        let internet = try XCTUnwrap(txs.first { $0.recurringRuleID == autoRule.id })
        XCTAssertEqual(internet.status, .confirmed)
        XCTAssertEqual(internet.generatedKey, "\(autoRule.id.uuidString)|2026-12-01")

        let retainer = try XCTUnwrap(txs.first { $0.recurringRuleID == manualRule.id })
        XCTAssertEqual(retainer.status, .expected)
    }

    func testRecurringGenerationCapsCatchUpAtTwelveEventsPerRule() throws {
        let context = makeContext()
        let rule = FinanceRecurringRule(
            title: "Daily Coffee",
            amount: 5,
            type: .expense,
            frequency: .daily,
            anchorDay: 1,
            startDate: date(2026, 11, 1)
        )
        context.insert(rule)
        try context.save()

        let now = date(2026, 12, 10) // 40 days later
        let report = FinanceRecurringService.generateDueTransactions(in: context, upTo: now, calendar: calendar)

        XCTAssertEqual(report.generatedCount, FinanceRecurringService.maxCatchUpPerRule)
        XCTAssertTrue(report.wasCapped)
        XCTAssertEqual(report.cappedRuleTitles, ["Daily Coffee"])
    }

    func testPausedRecurringRuleDoesNotGenerateTransactions() throws {
        let context = makeContext()
        let rule = FinanceRecurringRule(
            title: "Paused Gym",
            amount: 40,
            type: .expense,
            frequency: .monthly,
            anchorDay: 1,
            startDate: date(2026, 12, 1),
            isEnabled: false
        )
        context.insert(rule)
        try context.save()

        let report = FinanceRecurringService.generateDueTransactions(in: context, upTo: date(2026, 12, 15), calendar: calendar)
        XCTAssertEqual(report.generatedCount, 0)
        XCTAssertTrue(try context.fetch(FetchDescriptor<FinanceTransaction>()).isEmpty)
    }

    func testRecurringMonthlyPreservesThirtyFirstWithoutDrift() throws {
        let jan = date(2026, 1, 31)
        let feb = try XCTUnwrap(FinanceRecurringFrequency.monthly.nextOccurrence(after: jan, anchorDay: 31, calendar: calendar))
        XCTAssertEqual(calendar.component(.month, from: feb), 2)
        XCTAssertEqual(calendar.component(.day, from: feb), 28)

        let mar = try XCTUnwrap(FinanceRecurringFrequency.monthly.nextOccurrence(after: feb, anchorDay: 31, calendar: calendar))
        XCTAssertEqual(calendar.component(.month, from: mar), 3)
        XCTAssertEqual(calendar.component(.day, from: mar), 31)
    }

    func testDeleteRecurringRuleWithAndWithoutGeneratedTransactionsAndUndo() throws {
        let context = makeContext()
        let rule = FinanceRecurringRule(
            title: "Subscription",
            amount: 20,
            type: .expense,
            frequency: .monthly,
            anchorDay: 1,
            startDate: date(2026, 12, 1)
        )
        context.insert(rule)
        try context.save()
        _ = FinanceRecurringService.generateDueTransactions(in: context, upTo: date(2026, 12, 10), calendar: calendar)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceTransaction>()).count, 1)

        // Delete rule + generated transactions, then Undo
        let snapshot = FinanceDeletionService.deleteRecurringRule(rule, deleteGeneratedTransactions: true, in: context)
        XCTAssertTrue(try context.fetch(FetchDescriptor<FinanceRecurringRule>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<FinanceTransaction>()).isEmpty)

        try FinanceDeletionService.restore(snapshot, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceRecurringRule>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceTransaction>()).count, 1)

        // Delete rule only (keep generated transactions)
        let restoredRule = try XCTUnwrap(try context.fetch(FetchDescriptor<FinanceRecurringRule>()).first)
        _ = FinanceDeletionService.deleteRecurringRule(restoredRule, deleteGeneratedTransactions: false, in: context)
        XCTAssertTrue(try context.fetch(FetchDescriptor<FinanceRecurringRule>()).isEmpty)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceTransaction>()).count, 1)
    }

    // MARK: - F5: Debts & Loans

    func testDebtPartialPaymentsAutoSettleAndOverpaymentGuard() throws {
        let context = makeContext()
        let wallet = FinanceAccount(name: "Wallet", kind: .wallet, initialBalance: 500)
        context.insert(wallet)

        let debt = FinanceDebt(personName: "Ali", direction: .iOwe, principal: 200)
        context.insert(debt)
        try context.save()

        // Overpayment rejected
        XCTAssertThrowsError(
            try FinanceDebtService.recordPayment(debt: debt, amount: 250, in: context)
        ) { error in
            XCTAssertEqual(error as? FinanceDebtError, .overpayment(remaining: 200))
        }

        // Partial payment with account updates balance via .transfer without distorting expense report
        _ = try FinanceDebtService.recordPayment(
            debt: debt,
            amount: 80,
            date: date(2026, 12, 5),
            accountID: wallet.id,
            in: context
        )
        XCTAssertFalse(debt.isSettled)

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        XCTAssertEqual(txs.count, 1)
        XCTAssertEqual(txs.first?.type, .transfer)
        XCTAssertEqual(FinanceStoreService.currentBalance(for: wallet, transactions: txs), 420, accuracy: 0.0001)

        let monthSummary = FinanceAnalyticsEngine.summarizeMonth(
            FinanceMonthKey(year: 2026, month: 12),
            transactions: txs.map(\.snapshot),
            categories: []
        )
        XCTAssertEqual(monthSummary.totalExpenses, 0, accuracy: 0.0001)
        XCTAssertEqual(monthSummary.confirmedIncome, 0, accuracy: 0.0001)

        // Remaining payment auto-settles
        _ = try FinanceDebtService.recordPayment(
            debt: debt,
            amount: 120,
            date: date(2026, 12, 8),
            accountID: nil,
            in: context
        )
        XCTAssertTrue(debt.isSettled)
    }

    func testDeleteDebtAndUndoRestoresPayments() throws {
        let context = makeContext()
        let debt = FinanceDebt(personName: "Omar", direction: .owedToMe, principal: 150)
        context.insert(debt)
        _ = try FinanceDebtService.recordPayment(debt: debt, amount: 50, in: context)

        let snapshot = FinanceDeletionService.deleteDebt(debt, in: context)
        XCTAssertTrue(try context.fetch(FetchDescriptor<FinanceDebt>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<FinanceDebtPayment>()).isEmpty)

        try FinanceDeletionService.restore(snapshot, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceDebt>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceDebtPayment>()).count, 1)
    }

    func testDebtNotificationHidesAmountsAndNameWhenPrivacyLocked() {
        let debt = FinanceDebt(personName: "Khalid", direction: .iOwe, principal: 900)
        let locked = FinanceDebtService.notificationContent(
            for: debt,
            remaining: 900,
            isPrivacyLocked: true,
            isEnglish: false
        )
        XCTAssertEqual(locked.title, "تذكير مالي")
        XCTAssertFalse(locked.body.contains("900"))
        XCTAssertFalse(locked.body.contains("Khalid"))

        let unlocked = FinanceDebtService.notificationContent(
            for: debt,
            remaining: 900,
            isPrivacyLocked: false,
            isEnglish: false
        )
        XCTAssertTrue(unlocked.title.contains("Khalid"))
        XCTAssertTrue(unlocked.body.contains("900"))
    }

    // MARK: - F6: Savings Goals

    func testSavingsGoalProgressLinkedAccountVsManualAndMonthlySuggestion() {
        let savingsAcc = FinanceAccount(name: "Emergency", kind: .savings, initialBalance: 600)
        let tx = FinanceTransaction(
            type: .transfer,
            status: .confirmed,
            amount: 400,
            date: date(2026, 12, 1),
            title: "Save",
            targetAccountID: savingsAcc.id
        )

        let linkedGoal = FinanceSavingsGoal(
            title: "Emergency Fund",
            targetAmount: 2_500,
            targetDate: date(2027, 3, 10), // ~90 days from Dec 10 -> 3 months
            linkedAccountID: savingsAcc.id
        )
        let linkedProgress = FinanceSavingsGoalService.progress(
            for: linkedGoal,
            accounts: [savingsAcc],
            transactions: [tx],
            now: date(2026, 12, 10),
            calendar: calendar
        )
        XCTAssertEqual(linkedProgress.currentSaved, 1_000, accuracy: 0.0001)
        XCTAssertEqual(linkedProgress.remaining, 1_500, accuracy: 0.0001)
        XCTAssertEqual(linkedProgress.progressPercent, 40, accuracy: 0.0001)
        XCTAssertEqual(linkedProgress.suggestedMonthlyAmount ?? 0, 500, accuracy: 0.0001)
        XCTAssertFalse(linkedProgress.isCompleted)

        let manualGoal = FinanceSavingsGoal(
            title: "Laptop",
            targetAmount: 1_000,
            manualSaved: 1_000
        )
        let manualProgress = FinanceSavingsGoalService.progress(
            for: manualGoal,
            accounts: [savingsAcc],
            transactions: [tx],
            now: date(2026, 12, 10),
            calendar: calendar
        )
        XCTAssertTrue(manualProgress.isCompleted)
        XCTAssertEqual(manualProgress.remaining, 0, accuracy: 0.0001)
    }

    // MARK: - F7: Reports & CSV Export

    func testCSVExportHasUTF8BOMAndEscapesCommasAndQuotes() {
        let acc = FinanceAccount(name: "Main, Wallet", kind: .wallet, initialBalance: 100)
        let cat = FinanceCategory(key: "food", nameAr: "طعام", nameEn: "Food", kind: .expense)
        let tx = FinanceTransaction(
            type: .expense,
            status: .confirmed,
            amount: 25.5,
            date: date(2026, 12, 10),
            dayKey: "2026-12-10",
            title: "Lunch, \"Special\"",
            notes: "With friends",
            categoryID: cat.id,
            accountID: acc.id
        )

        let csv = FinanceAnalyticsEngine.exportCSV(
            transactions: [tx],
            categories: [cat],
            accounts: [acc],
            isEnglish: true
        )

        XCTAssertTrue(csv.hasPrefix("\u{FEFF}"))
        XCTAssertTrue(csv.contains("Date,Title,Type,Status,Amount,Category,Account,Target Account,Notes"))
        XCTAssertTrue(csv.contains("\"Lunch, \"\"Special\"\"\""))
        XCTAssertTrue(csv.contains("\"Main, Wallet\""))
        XCTAssertTrue(csv.contains("25.50"))
    }

    func testThreeMonthComparisonAndObligationsSummary() {
        let txs = [
            FinanceTransactionSnapshot(
                id: UUID(), type: .income, status: .confirmed, amount: 1_000,
                date: date(2026, 10, 5), dayKey: "2026-10-05", title: "Oct",
                categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil,
                workType: "", jobsCount: nil, hoursWorked: nil
            ),
            FinanceTransactionSnapshot(
                id: UUID(), type: .income, status: .confirmed, amount: 1_200,
                date: date(2026, 11, 5), dayKey: "2026-11-05", title: "Nov",
                categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil,
                workType: "", jobsCount: nil, hoursWorked: nil
            ),
            FinanceTransactionSnapshot(
                id: UUID(), type: .expense, status: .confirmed, amount: 400,
                date: date(2026, 12, 5), dayKey: "2026-12-05", title: "Dec",
                categoryID: nil, subcategoryName: "", accountID: nil, targetAccountID: nil,
                workType: "", jobsCount: nil, hoursWorked: nil
            )
        ]

        let trend = FinanceAnalyticsEngine.compareThreeMonths(
            endingAt: FinanceMonthKey(year: 2026, month: 12),
            transactions: txs,
            categories: [],
            calendar: calendar
        )
        XCTAssertEqual(trend.count, 3)
        XCTAssertEqual(trend[0].confirmedIncome, 1_000, accuracy: 0.0001)
        XCTAssertEqual(trend[1].confirmedIncome, 1_200, accuracy: 0.0001)
        XCTAssertEqual(trend[2].totalExpenses, 400, accuracy: 0.0001)

        let now = date(2026, 12, 10)
        let obligations = [
            FinanceObligation(title: "Paid recent", amount: 100, dueDate: date(2026, 12, 1), isPaid: true),
            FinanceObligation(title: "Overdue", amount: 250, dueDate: date(2026, 12, 8), isPaid: false),
            FinanceObligation(title: "Upcoming", amount: 300, dueDate: date(2026, 12, 15), isPaid: false)
        ]
        let obSummary = FinanceAnalyticsEngine.summarizeObligations(obligations, now: now, calendar: calendar)
        XCTAssertEqual(obSummary.paidCount, 1)
        XCTAssertEqual(obSummary.paidTotal, 100, accuracy: 0.0001)
        XCTAssertEqual(obSummary.overdueCount, 1)
        XCTAssertEqual(obSummary.overdueTotal, 250, accuracy: 0.0001)
        XCTAssertEqual(obSummary.upcomingCount, 1)
        XCTAssertEqual(obSummary.upcomingTotal, 300, accuracy: 0.0001)
    }

    // MARK: - Backup v8 Round-Trip

    func testBackupVersionEightExportsAndRestoresF4ToF6Models() throws {
        let source = makeContext()
        let acc = FinanceAccount(name: "Savings", kind: .savings, initialBalance: 500)
        source.insert(acc)

        let rule = FinanceRecurringRule(title: "Salary", amount: 3_000, type: .income, accountID: acc.id, frequency: .monthly, anchorDay: 1)
        let debt = FinanceDebt(personName: "Sami", direction: .owedToMe, principal: 400)
        let payment = FinanceDebtPayment(debtID: debt.id, amount: 100, accountID: acc.id)
        let goal = FinanceSavingsGoal(title: "Car", targetAmount: 5_000, linkedAccountID: acc.id)
        source.insert(rule)
        source.insert(debt)
        source.insert(payment)
        source.insert(goal)
        try source.save()

        let data = try BackupService.export(from: source)

        let dest = makeContext()
        _ = try BackupService.restore(data, into: dest)

        XCTAssertEqual(try dest.fetch(FetchDescriptor<FinanceRecurringRule>()).count, 1)
        XCTAssertEqual(try dest.fetch(FetchDescriptor<FinanceDebt>()).count, 1)
        XCTAssertEqual(try dest.fetch(FetchDescriptor<FinanceDebtPayment>()).count, 1)
        XCTAssertEqual(try dest.fetch(FetchDescriptor<FinanceSavingsGoal>()).count, 1)
    }
}

@MainActor
final class FinanceF4ToF6MigrationTests: XCTestCase {

    private let calendar = Calendar.gregorian(timeZone: TimeZone(secondsFromGMT: 0)!)

    func testV7StoreMigratesThroughV10KeepingTransactionsAndObligationsIntact() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("finance-v7-v10-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("store.sqlite")

        let txID = UUID()
        let obID = UUID()
        let txDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!

        // 1. Seed V7 store
        do {
            let v7Schema = Schema(versionedSchema: AppSchemaV7.self)
            let config = ModelConfiguration("V7", schema: v7Schema, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: v7Schema, configurations: [config])
            let ctx = container.mainContext

            let legacyTx = AppSchemaV7.FinanceTransaction(
                id: txID,
                type: .expense,
                status: .confirmed,
                amount: 75,
                date: txDate,
                title: "Groceries"
            )
            let legacyOb = FinanceObligation(
                id: obID,
                title: "Water Bill",
                amount: 45,
                dueDate: txDate,
                isPaid: false
            )
            ctx.insert(legacyTx)
            ctx.insert(legacyOb)
            try ctx.save()
        }

        // 2. Open with V10 + AppMigrationPlan (V7 -> V8 -> V9 -> V10)
        let v10Schema = Schema(versionedSchema: AppSchemaV10.self)
        let v10Config = ModelConfiguration("V10", schema: v10Schema, url: storeURL, cloudKitDatabase: .none)
        let v10Container = try ModelContainer(
            for: v10Schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: [v10Config]
        )
        let context = v10Container.mainContext

        let txs = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let restoredTx = try XCTUnwrap(txs.first { $0.id == txID })
        XCTAssertEqual(restoredTx.title, "Groceries")
        XCTAssertEqual(restoredTx.amount, 75, accuracy: 0.0001)
        XCTAssertNil(restoredTx.recurringRuleID)
        XCTAssertEqual(restoredTx.generatedKey, "")

        let obligations = try context.fetch(FetchDescriptor<FinanceObligation>())
        let restoredOb = try XCTUnwrap(obligations.first { $0.id == obID })
        XCTAssertEqual(restoredOb.title, "Water Bill")
        XCTAssertEqual(restoredOb.amount, 45, accuracy: 0.0001)

        // Verify new F4-F6 models can be inserted and fetched post-migration
        context.insert(FinanceRecurringRule(title: "Gym", amount: 30))
        context.insert(FinanceDebt(personName: "Zaid", principal: 100))
        context.insert(FinanceSavingsGoal(title: "Trip", targetAmount: 1_000))
        try context.save()

        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceRecurringRule>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceDebt>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceSavingsGoal>()).count, 1)
    }
}
