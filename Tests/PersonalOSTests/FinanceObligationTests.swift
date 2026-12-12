import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class FinanceObligationTests: XCTestCase {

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

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func makeAccount(
        _ context: ModelContext,
        name: String = "Wallet",
        initialBalance: Double = 1_000
    ) -> FinanceAccount {
        let account = FinanceAccount(name: name, kind: .wallet, initialBalance: initialBalance)
        context.insert(account)
        return account
    }

    private func makeExpenseCategory(_ context: ModelContext) -> FinanceCategory {
        let category = FinanceCategory(
            key: "bills",
            nameAr: "فواتير",
            nameEn: "Bills",
            kind: .expense,
            isSystem: true
        )
        context.insert(category)
        return category
    }

    private func makeUncategorized(_ context: ModelContext) -> FinanceCategory {
        let category = FinanceCategory(
            key: "expense_uncategorized",
            nameAr: "غير مصنّف",
            nameEn: "Uncategorized",
            kind: .expense,
            isSystem: true,
            isUncategorized: true
        )
        context.insert(category)
        return category
    }

    @discardableResult
    private func makeObligation(
        _ context: ModelContext,
        title: String = "Rent",
        amount: Double = 100,
        dueDate: Date,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        isPaid: Bool = false,
        recurrence: FinanceObligationRecurrence = .none,
        anchorDay: Int = 0,
        generatedFromID: UUID? = nil
    ) -> FinanceObligation {
        let obligation = FinanceObligation(
            title: title,
            amount: amount,
            dueDate: dueDate,
            categoryID: categoryID,
            isPaid: isPaid,
            paidTransactionID: nil,
            accountID: accountID,
            recurrence: recurrence,
            recurrenceAnchorDay: anchorDay,
            generatedFromID: generatedFromID
        )
        context.insert(obligation)
        return obligation
    }

    private func transactions(in context: ModelContext) throws -> [FinanceTransaction] {
        try context.fetch(FetchDescriptor<FinanceTransaction>())
    }

    private func balance(_ account: FinanceAccount, in context: ModelContext) throws -> Double {
        FinanceStoreService.currentBalance(for: account, transactions: try transactions(in: context))
    }

    // MARK: - Payment

    func testPaymentCreatesOneConfirmedExpenseAndDeductsBalance() throws {
        let context = makeContext()
        let account = makeAccount(context)
        let category = makeExpenseCategory(context)
        let obligation = makeObligation(
            context,
            amount: 100,
            dueDate: date(2026, 12, 10),
            categoryID: category.id,
            accountID: account.id
        )
        try context.save()

        let result = try FinanceDeletionService.payObligation(
            obligation,
            amount: 120,
            date: date(2026, 12, 10),
            accountID: account.id,
            in: context
        )

        XCTAssertTrue(result.didCreateTransaction)
        XCTAssertNotNil(result.snapshot)
        let all = try transactions(in: context)
        XCTAssertEqual(all.count, 1)
        let transaction = try XCTUnwrap(all.first)
        XCTAssertEqual(transaction.type, .expense)
        XCTAssertEqual(transaction.status, .confirmed)
        XCTAssertEqual(transaction.amount, 120, accuracy: 0.0001)
        XCTAssertEqual(transaction.accountID, account.id)
        XCTAssertEqual(transaction.categoryID, category.id)
        XCTAssertTrue(obligation.isPaid)
        XCTAssertEqual(obligation.paidTransactionID, transaction.id)
        XCTAssertEqual(try balance(account, in: context), 880, accuracy: 0.0001)
    }

    func testPayingTwiceDoesNotCreateASecondTransaction() throws {
        let context = makeContext()
        let account = makeAccount(context)
        let category = makeExpenseCategory(context)
        let obligation = makeObligation(
            context,
            dueDate: date(2026, 12, 10),
            categoryID: category.id,
            accountID: account.id
        )
        try context.save()

        _ = try FinanceDeletionService.payObligation(
            obligation, amount: 100, date: date(2026, 12, 10), accountID: account.id, in: context
        )
        let second = try FinanceDeletionService.payObligation(
            obligation, amount: 100, date: date(2026, 12, 10), accountID: account.id, in: context
        )

        XCTAssertFalse(second.didCreateTransaction)
        XCTAssertNil(second.snapshot)
        XCTAssertEqual(try transactions(in: context).count, 1)
        XCTAssertEqual(try balance(account, in: context), 900, accuracy: 0.0001)
    }

    func testPaymentWithoutAnAccountIsPrevented() throws {
        let context = makeContext()
        let category = makeExpenseCategory(context)
        let obligation = makeObligation(
            context,
            dueDate: date(2026, 12, 10),
            categoryID: category.id
        )
        try context.save()

        XCTAssertThrowsError(
            try FinanceDeletionService.payObligation(
                obligation,
                amount: 100,
                date: date(2026, 12, 10),
                accountID: UUID(),
                in: context
            )
        ) { error in
            XCTAssertEqual(error as? FinanceDeletionError, .noPaymentAccount)
        }
        XCTAssertFalse(obligation.isPaid)
        XCTAssertNil(obligation.paidTransactionID)
        XCTAssertTrue(try transactions(in: context).isEmpty)
    }

    func testUncategorizedFallbackIsUsedWhenObligationHasNoCategory() throws {
        let context = makeContext()
        let account = makeAccount(context)
        let uncategorized = makeUncategorized(context)
        let obligation = makeObligation(
            context,
            dueDate: date(2026, 12, 10),
            accountID: account.id
        )
        try context.save()

        _ = try FinanceDeletionService.payObligation(
            obligation, amount: 50, date: date(2026, 12, 10), accountID: account.id, in: context
        )

        XCTAssertEqual(try transactions(in: context).first?.categoryID, uncategorized.id)
    }

    func testUndoPaymentDeletesTransactionAndGeneratedNextAndRestoresBalance() throws {
        let context = makeContext()
        let account = makeAccount(context)
        let category = makeExpenseCategory(context)
        let obligation = makeObligation(
            context,
            amount: 100,
            dueDate: date(2026, 1, 31),
            categoryID: category.id,
            accountID: account.id,
            recurrence: .monthly,
            anchorDay: 31
        )
        try context.save()

        let result = try FinanceDeletionService.payObligation(
            obligation, amount: 100, date: date(2026, 1, 20), accountID: account.id, in: context
        )
        let snapshot = try XCTUnwrap(result.snapshot)
        XCTAssertEqual(try transactions(in: context).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceObligation>()).count, 2)
        XCTAssertEqual(try balance(account, in: context), 900, accuracy: 0.0001)

        try FinanceDeletionService.undoObligationPayment(snapshot, in: context)

        XCTAssertTrue(try transactions(in: context).isEmpty)
        XCTAssertFalse(obligation.isPaid)
        XCTAssertNil(obligation.paidTransactionID)
        XCTAssertEqual(try context.fetch(FetchDescriptor<FinanceObligation>()).count, 1)
        XCTAssertEqual(try balance(account, in: context), 1_000, accuracy: 0.0001)
    }

    // MARK: - Recurrence

    func testMonthlyRecurrenceClipsToMonthEndWithoutDrift() throws {
        let january = date(2026, 1, 31)
        let february = try XCTUnwrap(
            FinanceObligationRecurrence.monthly.nextDueDate(after: january, anchorDay: 31, calendar: calendar)
        )
        XCTAssertEqual(calendar.dateComponents([.year, .month, .day], from: february).day, 28)
        XCTAssertEqual(calendar.component(.month, from: february), 2)

        let march = try XCTUnwrap(
            FinanceObligationRecurrence.monthly.nextDueDate(after: february, anchorDay: 31, calendar: calendar)
        )
        XCTAssertEqual(calendar.component(.month, from: march), 3)
        XCTAssertEqual(calendar.component(.day, from: march), 31)

        let leapFebruary = try XCTUnwrap(
            FinanceObligationRecurrence.monthly.nextDueDate(
                after: date(2028, 1, 31),
                anchorDay: 31,
                calendar: calendar
            )
        )
        XCTAssertEqual(calendar.component(.month, from: leapFebruary), 2)
        XCTAssertEqual(calendar.component(.day, from: leapFebruary), 29)
    }

    func testWeeklyAndYearlyRecurrence() throws {
        let weekly = try XCTUnwrap(
            FinanceObligationRecurrence.weekly.nextDueDate(
                after: date(2026, 12, 10),
                anchorDay: 0,
                calendar: calendar
            )
        )
        XCTAssertEqual(calendar.dateComponents([.year, .month, .day], from: weekly).day, 17)

        let normalYear = try XCTUnwrap(
            FinanceObligationRecurrence.yearly.nextDueDate(
                after: date(2024, 2, 29),
                anchorDay: 29,
                calendar: calendar
            )
        )
        XCTAssertEqual(calendar.component(.year, from: normalYear), 2025)
        XCTAssertEqual(calendar.component(.month, from: normalYear), 2)
        XCTAssertEqual(calendar.component(.day, from: normalYear), 28)

        let leapYear = try XCTUnwrap(
            FinanceObligationRecurrence.yearly.nextDueDate(
                after: date(2027, 2, 28),
                anchorDay: 29,
                calendar: calendar
            )
        )
        XCTAssertEqual(calendar.component(.year, from: leapYear), 2028)
        XCTAssertEqual(calendar.component(.day, from: leapYear), 29)
    }

    func testNoDuplicateGeneratedObligationForSameSource() throws {
        let context = makeContext()
        let account = makeAccount(context)
        let source = makeObligation(
            context,
            dueDate: date(2026, 1, 31),
            accountID: account.id,
            recurrence: .monthly,
            anchorDay: 31
        )
        let existingChild = makeObligation(
            context,
            dueDate: date(2026, 2, 28),
            accountID: account.id,
            recurrence: .monthly,
            anchorDay: 31,
            generatedFromID: source.id
        )
        try context.save()

        let result = try FinanceDeletionService.payObligation(
            source, amount: 100, date: date(2026, 1, 20), accountID: account.id, in: context
        )

        XCTAssertNil(result.snapshot?.generatedNextObligationID)
        let children = try context.fetch(FetchDescriptor<FinanceObligation>()).filter {
            $0.generatedFromID == source.id
        }
        XCTAssertEqual(children.count, 1)
        XCTAssertEqual(children.first?.id, existingChild.id)
    }

    // MARK: - Linked transaction deletion

    func testDeletingLinkedTransactionMarksObligationUnpaidAndUndoRelinks() throws {
        let context = makeContext()
        let account = makeAccount(context)
        let category = makeExpenseCategory(context)
        let obligation = makeObligation(
            context,
            dueDate: date(2026, 12, 10),
            categoryID: category.id,
            accountID: account.id
        )
        try context.save()

        _ = try FinanceDeletionService.payObligation(
            obligation, amount: 100, date: date(2026, 12, 10), accountID: account.id, in: context
        )
        let transaction = try XCTUnwrap(try transactions(in: context).first)

        let snapshot = FinanceDeletionService.deleteTransaction(transaction, in: context)
        XCTAssertFalse(obligation.isPaid)
        XCTAssertNil(obligation.paidTransactionID)
        XCTAssertTrue(try transactions(in: context).isEmpty)

        try FinanceDeletionService.restore(snapshot, in: context)
        XCTAssertTrue(obligation.isPaid)
        XCTAssertEqual(obligation.paidTransactionID, transaction.id)
        XCTAssertEqual(try transactions(in: context).count, 1)
    }

    // MARK: - Grouping

    func testGroupingBoundariesAndPaidWindow() throws {
        let context = makeContext()
        let now = date(2026, 12, 10, hour: 9)
        let overdue = makeObligation(context, title: "Overdue", dueDate: date(2026, 12, 9))
        let today = makeObligation(context, title: "Today", dueDate: date(2026, 12, 10))
        let exactlySeven = makeObligation(context, title: "Seven", dueDate: date(2026, 12, 17))
        let eight = makeObligation(context, title: "Eight", dueDate: date(2026, 12, 18))
        let paidRecent = makeObligation(
            context, title: "Paid recent", dueDate: date(2026, 12, 1), isPaid: true
        )
        let paidOld = makeObligation(
            context, title: "Paid old", dueDate: date(2026, 10, 1), isPaid: true
        )
        try context.save()

        let groups = FinanceObligationGrouping.groups([overdue, today, exactlySeven, eight, paidRecent, paidOld], now: now, calendar: calendar)

        let overdueGroup = try XCTUnwrap(groups.first { $0.kind == .overdue })
        XCTAssertEqual(overdueGroup.obligations.map(\.title), ["Overdue"])

        let soonGroup = try XCTUnwrap(groups.first { $0.kind == .soon })
        XCTAssertEqual(soonGroup.obligations.map(\.title), ["Today", "Seven"])

        let laterGroup = try XCTUnwrap(groups.first { $0.kind == .later })
        XCTAssertEqual(laterGroup.obligations.map(\.title), ["Eight"])

        let paidGroup = try XCTUnwrap(groups.first { $0.kind == .paid })
        XCTAssertEqual(paidGroup.obligations.map(\.title), ["Paid recent"])
        XCTAssertEqual(FinanceObligationGrouping.overdueCount([overdue, today], now: now, calendar: calendar), 1)
    }

    // MARK: - Reminder planning

    func testReminderCandidatesStayWithinLimitAndExcludePaid() throws {
        let context = makeContext()
        let now = date(2026, 12, 10, hour: 8)
        var obligations: [FinanceObligation] = []
        for index in 0..<15 {
            obligations.append(
                makeObligation(
                    context,
                    title: "Obligation \(index)",
                    dueDate: calendar.date(byAdding: .day, value: index + 1, to: now)!
                )
            )
        }
        let paid = makeObligation(
            context,
            title: "Paid",
            dueDate: calendar.date(byAdding: .day, value: 2, to: now)!,
            isPaid: true
        )
        try context.save()

        let settings = FinanceObligationReminderSettings(
            isEnabled: true,
            daysBefore: 1,
            minutesOfDay: 9 * 60,
            includeAmount: false
        )
        let candidates = FinanceObligationReminder.candidates(
            obligations: obligations + [paid],
            settings: settings,
            now: now,
            calendar: calendar
        )
        let planned = FinanceObligationReminder.plannedCandidates(
            obligations: obligations + [paid],
            settings: settings,
            budget: 20,
            now: now,
            calendar: calendar
        )

        XCTAssertLessThanOrEqual(Set(candidates.map(\.obligationID)).count, FinanceObligationReminder.maxObligations)
        XCTAssertLessThanOrEqual(candidates.count, FinanceObligationReminder.maxRequests)
        XCTAssertLessThanOrEqual(planned.count, FinanceObligationReminder.maxRequests)
        XCTAssertFalse(planned.contains { $0.obligationID == paid.id })
        XCTAssertEqual(Set(planned.map(\.identifier)).count, planned.count)
    }

    func testReminderIdentifiersAreStableAndStaleOnPaidOrDeleted() {
        let id = UUID()
        let before = FinanceObligationReminder.identifier(obligationID: id, kind: .before)
        let due = FinanceObligationReminder.identifier(obligationID: id, kind: .due)
        XCTAssertTrue(before.hasPrefix("finance.obligation.\(id.uuidString)."))
        XCTAssertNotEqual(before, due)

        let stale = FinanceObligationReminder.staleIdentifiers(
            pending: [before, due, "habit.other"],
            desired: [due]
        )
        XCTAssertEqual(stale, [before])
    }

    func testReminderContentIsNeutralWhenPrivacyLockIsEnabled() {
        let unlocked = FinanceObligationReminder.content(
            title: "Rent",
            amount: 5_000,
            dueDate: date(2026, 12, 15),
            kind: .due,
            isPrivacyLocked: false,
            includeAmount: true,
            isEnglish: false,
            calendar: calendar
        )
        XCTAssertEqual(unlocked.title, "Rent")
        XCTAssertTrue(unlocked.body.contains("5"))

        let locked = FinanceObligationReminder.content(
            title: "Rent",
            amount: 5_000,
            dueDate: date(2026, 12, 15),
            kind: .due,
            isPrivacyLocked: true,
            includeAmount: true,
            isEnglish: false,
            calendar: calendar
        )
        XCTAssertEqual(locked.title, "تذكير مالي")
        XCTAssertFalse(locked.body.contains("Rent"))
        XCTAssertFalse(locked.body.contains("5"))
    }

    // MARK: - Backup compatibility

    func testImportingVersionSixBackupKeepsLegacyObligationsAndDefaults() throws {
        let context = makeContext()
        let obligationID = UUID()
        let file = BackupFile(
            format: BackupFile.formatName,
            version: 6,
            exportedAt: .now,
            groups: [],
            habits: [],
            tasks: [],
            goals: [],
            goalLinks: [],
            financeObligations: [
                BackupFinanceObligation(
                    id: obligationID,
                    title: "Legacy rent",
                    amount: 800,
                    dueDate: date(2026, 12, 20),
                    categoryID: nil,
                    isPaid: false,
                    createdAt: date(2026, 11, 1)
                )
            ]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(file)

        _ = try BackupService.restore(data, into: context)

        let obligations = try context.fetch(FetchDescriptor<FinanceObligation>())
        let restored = try XCTUnwrap(obligations.first { $0.id == obligationID })
        XCTAssertEqual(restored.title, "Legacy rent")
        XCTAssertEqual(restored.amount, 800, accuracy: 0.0001)
        XCTAssertEqual(restored.isPaid, false)
        XCTAssertNil(restored.paidTransactionID)
        XCTAssertNil(restored.accountID)
        XCTAssertEqual(restored.recurrence, .none)
        XCTAssertEqual(restored.recurrenceAnchorDay, 0)
        XCTAssertNil(restored.generatedFromID)
    }
}

@MainActor
final class FinanceObligationMigrationTests: XCTestCase {

    private let calendar = Calendar.gregorian(timeZone: TimeZone(secondsFromGMT: 0)!)

    func testV6StoreMigratesToV7WithDefaultsAndIntactValues() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("finance-migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("store.sqlite")

        let paidID = UUID()
        let unpaidID = UUID()
        let dueDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15))!

        try seedV6Store(at: storeURL, paidID: paidID, unpaidID: unpaidID, dueDate: dueDate)

        let v7Schema = Schema(versionedSchema: AppSchemaV7.self)
        let configuration = ModelConfiguration(
            "V7",
            schema: v7Schema,
            url: storeURL,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(
            for: v7Schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext
        let obligations = try context.fetch(FetchDescriptor<FinanceObligation>())
        XCTAssertEqual(obligations.count, 2)

        let paid = try XCTUnwrap(obligations.first { $0.id == paidID })
        XCTAssertEqual(paid.title, "Old paid")
        XCTAssertEqual(paid.amount, 250, accuracy: 0.0001)
        XCTAssertTrue(paid.isPaid)
        XCTAssertEqual(paid.dueDate, dueDate)
        XCTAssertNil(paid.paidTransactionID)
        XCTAssertNil(paid.accountID)
        XCTAssertEqual(paid.recurrence, .none)
        XCTAssertEqual(paid.recurrenceAnchorDay, 0)
        XCTAssertNil(paid.generatedFromID)

        let unpaid = try XCTUnwrap(obligations.first { $0.id == unpaidID })
        XCTAssertEqual(unpaid.title, "Old unpaid")
        XCTAssertEqual(unpaid.amount, 90, accuracy: 0.0001)
        XCTAssertFalse(unpaid.isPaid)
    }

    private func seedV6Store(at url: URL, paidID: UUID, unpaidID: UUID, dueDate: Date) throws {
        let schema = Schema(versionedSchema: AppSchemaV6.self)
        let configuration = ModelConfiguration(
            "V6",
            schema: schema,
            url: url,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = container.mainContext

        let paid = AppSchemaV6.FinanceObligation(
            id: paidID,
            title: "Old paid",
            amount: 250,
            dueDate: dueDate,
            isPaid: true
        )
        let unpaid = AppSchemaV6.FinanceObligation(
            id: unpaidID,
            title: "Old unpaid",
            amount: 90,
            dueDate: dueDate
        )
        context.insert(paid)
        context.insert(unpaid)
        try context.save()
    }
}
