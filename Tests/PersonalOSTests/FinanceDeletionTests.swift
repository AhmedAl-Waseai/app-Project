import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class FinanceDeletionTests: XCTestCase {

    private var containers: [ModelContainer] = []

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeContext() -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return container.mainContext
    }

    private func allTransactions(_ context: ModelContext) -> [FinanceTransaction] {
        (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
    }

    private func allCategories(_ context: ModelContext) -> [FinanceCategory] {
        (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
    }

    private func allBudgets(_ context: ModelContext) -> [FinanceBudget] {
        (try? context.fetch(FetchDescriptor<FinanceBudget>())) ?? []
    }

    private func allRules(_ context: ModelContext) -> [FinanceCategorizationRule] {
        (try? context.fetch(FetchDescriptor<FinanceCategorizationRule>())) ?? []
    }

    private func allAccounts(_ context: ModelContext) -> [FinanceAccount] {
        (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
    }

    private func allObligations(_ context: ModelContext) -> [FinanceObligation] {
        (try? context.fetch(FetchDescriptor<FinanceObligation>())) ?? []
    }

    private func makeUncategorized(kind: FinanceTransactionType) -> FinanceCategory {
        FinanceCategory(
            key: kind == .income ? "income_uncategorized" : "expense_uncategorized",
            nameAr: "غير مصنّف",
            nameEn: "Uncategorized",
            kind: kind,
            isSystem: true,
            isUncategorized: true
        )
    }

    // MARK: - Transactions

    func testDeleteAndRestoreTransactionRestoresBalance() throws {
        let context = makeContext()
        let account = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 1000)
        let other = FinanceAccount(name: "Bank", kind: .bank, initialBalance: 500)
        context.insert(account)
        context.insert(other)

        let income = FinanceTransaction(type: .income, amount: 2000, title: "Salary", accountID: account.id)
        let expense = FinanceTransaction(type: .expense, amount: 300, title: "Rent", accountID: account.id)
        let transfer = FinanceTransaction(type: .transfer, amount: 100, title: "Move", accountID: account.id, targetAccountID: other.id)
        context.insert(income)
        context.insert(expense)
        context.insert(transfer)
        try context.save()

        let beforeSource = FinanceStoreService.currentBalance(for: account, transactions: allTransactions(context))
        let beforeTarget = FinanceStoreService.currentBalance(for: other, transactions: allTransactions(context))
        XCTAssertEqual(beforeSource, 1000 + 2000 - 300 - 100)
        XCTAssertEqual(beforeTarget, 600)

        for tx in [income, expense, transfer] {
            let snapshot = FinanceDeletionService.deleteTransaction(tx, in: context)
            XCTAssertFalse(allTransactions(context).contains { $0.id == tx.id })
            try FinanceDeletionService.restore(snapshot, in: context)
            XCTAssertTrue(allTransactions(context).contains { $0.id == tx.id })
        }

        XCTAssertEqual(FinanceStoreService.currentBalance(for: account, transactions: allTransactions(context)), beforeSource)
        XCTAssertEqual(FinanceStoreService.currentBalance(for: other, transactions: allTransactions(context)), beforeTarget)
    }

    // MARK: - Accounts

    func testAccountWithTransactionsCannotBeDeletedDirectly() throws {
        let context = makeContext()
        let account = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 100)
        context.insert(account)
        let tx = FinanceTransaction(type: .expense, amount: 20, title: "Coffee", accountID: account.id)
        context.insert(tx)
        try context.save()

        XCTAssertThrowsError(
            try FinanceDeletionService.deleteAccount(
                account,
                destination: nil,
                initialBalanceHandling: .discard,
                in: context
            )
        ) { error in
            guard case FinanceDeletionError.accountHasTransactions(let count) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(count, 1)
        }
        XCTAssertEqual(allAccounts(context).count, 1)
    }

    func testMoveTransactionsKeepsTotalBalancesWithMergedOpeningBalance() throws {
        let context = makeContext()
        let source = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 100)
        let target = FinanceAccount(name: "Bank", kind: .bank, initialBalance: 50)
        let destination = FinanceAccount(name: "Wallet", kind: .wallet, initialBalance: 0)
        context.insert(source)
        context.insert(target)
        context.insert(destination)

        let expense = FinanceTransaction(type: .expense, amount: 30, title: "Lunch", accountID: source.id)
        let income = FinanceTransaction(type: .income, amount: 20, title: "Gift", accountID: source.id)
        let transfer = FinanceTransaction(type: .transfer, amount: 10, title: "Move", accountID: source.id, targetAccountID: target.id)
        context.insert(expense)
        context.insert(income)
        context.insert(transfer)
        try context.save()

        let beforeTotal = (allAccounts(context)).reduce(0.0) {
            $0 + FinanceStoreService.currentBalance(for: $1, transactions: allTransactions(context))
        }

        let snapshot = try FinanceDeletionService.deleteAccount(
            source,
            destination: destination,
            initialBalanceHandling: .mergeIntoDestination,
            in: context
        )

        XCTAssertFalse(allAccounts(context).contains { $0.id == source.id })
        XCTAssertFalse(allTransactions(context).contains { $0.accountID == source.id || $0.targetAccountID == source.id })
        XCTAssertEqual(expense.accountID, destination.id)
        XCTAssertEqual(income.accountID, destination.id)
        XCTAssertEqual(transfer.accountID, destination.id)
        XCTAssertEqual(transfer.targetAccountID, target.id)

        let afterTotal = (allAccounts(context)).reduce(0.0) {
            $0 + FinanceStoreService.currentBalance(for: $1, transactions: allTransactions(context))
        }
        XCTAssertEqual(beforeTotal, afterTotal, accuracy: 0.0001)

        try FinanceDeletionService.restore(snapshot, in: context)

        XCTAssertTrue(allAccounts(context).contains { $0.id == source.id })
        XCTAssertEqual(expense.accountID, source.id)
        XCTAssertEqual(income.accountID, source.id)
        XCTAssertEqual(transfer.accountID, source.id)
        XCTAssertEqual(transfer.targetAccountID, target.id)
        XCTAssertEqual(allAccounts(context).first(where: { $0.id == destination.id })?.initialBalance, 0)
        // معاملة التسوية المؤقتة أُزيلت بالتراجع.
        XCTAssertEqual(allTransactions(context).filter { $0.title.contains("رصيد افتتاحي") || $0.title.contains("Opening balance") }.count, 0)
    }

    func testTransferBecomingSelfTransferIsRejected() throws {
        let context = makeContext()
        let source = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 100)
        let target = FinanceAccount(name: "Bank", kind: .bank, initialBalance: 50)
        context.insert(source)
        context.insert(target)
        let transfer = FinanceTransaction(type: .transfer, amount: 10, title: "Move", accountID: source.id, targetAccountID: target.id)
        context.insert(transfer)
        try context.save()

        let preview = FinanceDeletionService.previewAccountTransfer(
            source,
            destination: target,
            initialBalanceHandling: .mergeIntoDestination,
            transactions: allTransactions(context)
        )
        XCTAssertEqual(preview.conflictingTransferCount, 1)
        XCTAssertFalse(preview.canProceed)

        XCTAssertThrowsError(
            try FinanceDeletionService.deleteAccount(
                source,
                destination: target,
                initialBalanceHandling: .mergeIntoDestination,
                in: context
            )
        ) { error in
            guard case FinanceDeletionError.transferWouldBecomeSameAccount(let count) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(count, 1)
        }
        XCTAssertTrue(allAccounts(context).contains { $0.id == source.id })
    }

    func testDeletingEmptyAccountWithOpeningBalanceIntoDestination() throws {
        let context = makeContext()
        let source = FinanceAccount(name: "Old", kind: .cash, initialBalance: 400)
        let destination = FinanceAccount(name: "New", kind: .bank, initialBalance: 0)
        context.insert(source)
        context.insert(destination)
        try context.save()

        let snapshot = try FinanceDeletionService.deleteAccount(
            source,
            destination: destination,
            initialBalanceHandling: .mergeIntoDestination,
            in: context
        )

        XCTAssertEqual(
            FinanceStoreService.currentBalance(for: destination, transactions: allTransactions(context)),
            400,
            accuracy: 0.0001
        )

        try FinanceDeletionService.restore(snapshot, in: context)
        XCTAssertEqual(
            FinanceStoreService.currentBalance(for: destination, transactions: allTransactions(context)),
            0,
            accuracy: 0.0001
        )
        XCTAssertEqual(allAccounts(context).first(where: { $0.id == source.id })?.initialBalance, 400)
    }

    // MARK: - Categories

    func testDeleteCategoryMovesTransactionsAndDeletesBudgetAndRulesThenRestore() throws {
        let context = makeContext()
        let coffee = FinanceCategory(key: "coffee", nameAr: "قهوة", nameEn: "Coffee", kind: .expense)
        let uncategorized = makeUncategorized(kind: .expense)
        context.insert(coffee)
        context.insert(uncategorized)

        let tx1 = FinanceTransaction(type: .expense, amount: 15, title: "Latte", categoryID: coffee.id)
        let tx2 = FinanceTransaction(type: .expense, amount: 20, title: "Espresso", categoryID: coffee.id)
        context.insert(tx1)
        context.insert(tx2)

        let budget = FinanceBudget(categoryID: coffee.id, monthlyLimit: 200)
        let rule = FinanceCategorizationRule(normalizedKeyword: "latte", categoryID: coffee.id, transactionType: .expense)
        context.insert(budget)
        context.insert(rule)
        try context.save()

        let plan = FinanceDeletionService.planCategoryDeletion(
            coffee,
            transactions: allTransactions(context),
            categories: allCategories(context),
            budgets: allBudgets(context),
            rules: allRules(context)
        )
        XCTAssertEqual(plan.transactionCount, 2)
        XCTAssertEqual(plan.budgetCount, 1)
        XCTAssertEqual(plan.ruleCount, 1)
        XCTAssertTrue(plan.canDelete)

        let categoryID = coffee.id
        let budgetID = budget.id
        let ruleID = rule.id
        let snapshot = try FinanceDeletionService.deleteCategory(coffee, in: context)

        XCTAssertFalse(allCategories(context).contains { $0.id == categoryID })
        XCTAssertEqual(tx1.categoryID, uncategorized.id)
        XCTAssertEqual(tx2.categoryID, uncategorized.id)
        XCTAssertTrue(allBudgets(context).isEmpty)
        XCTAssertTrue(allRules(context).isEmpty)

        try FinanceDeletionService.restore(snapshot, in: context)

        XCTAssertTrue(allCategories(context).contains { $0.id == categoryID })
        XCTAssertEqual(tx1.categoryID, categoryID)
        XCTAssertEqual(tx2.categoryID, categoryID)
        XCTAssertTrue(allBudgets(context).contains { $0.id == budgetID && $0.categoryID == categoryID })
        XCTAssertTrue(allRules(context).contains { $0.id == ruleID && $0.categoryID == categoryID })
    }

    func testDeleteCategoryWithSubcategoriesIsBlocked() throws {
        let context = makeContext()
        let parent = FinanceCategory(key: "parent", nameAr: "أساسي", nameEn: "Parent", kind: .expense)
        let child = FinanceCategory(key: "child", nameAr: "فرعي", nameEn: "Child", kind: .expense, parentCategoryID: parent.id)
        let uncategorized = makeUncategorized(kind: .expense)
        context.insert(parent)
        context.insert(child)
        context.insert(uncategorized)
        try context.save()

        let plan = FinanceDeletionService.planCategoryDeletion(
            parent,
            transactions: [],
            categories: allCategories(context),
            budgets: [],
            rules: []
        )
        XCTAssertEqual(plan.blocker, .hasSubcategories(1))
        XCTAssertFalse(plan.canDelete)

        XCTAssertThrowsError(try FinanceDeletionService.deleteCategory(parent, in: context)) { error in
            guard case FinanceDeletionError.categoryHasSubcategories(let count) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(count, 1)
        }
        XCTAssertTrue(allCategories(context).contains { $0.id == parent.id })
    }

    func testSystemAndUncategorizedCategoriesAreBlocked() throws {
        let context = makeContext()
        let system = FinanceCategory(key: "food", nameAr: "طعام", nameEn: "Food", kind: .expense, isSystem: true)
        let uncategorized = makeUncategorized(kind: .expense)
        context.insert(system)
        context.insert(uncategorized)
        try context.save()

        let systemPlan = FinanceDeletionService.planCategoryDeletion(
            system,
            transactions: [],
            categories: allCategories(context),
            budgets: [],
            rules: []
        )
        XCTAssertEqual(systemPlan.blocker, .systemCategory)

        let uncategorizedPlan = FinanceDeletionService.planCategoryDeletion(
            uncategorized,
            transactions: [],
            categories: allCategories(context),
            budgets: [],
            rules: []
        )
        XCTAssertEqual(uncategorizedPlan.blocker, .uncategorizedCategory)

        XCTAssertThrowsError(try FinanceDeletionService.deleteCategory(system, in: context))
        XCTAssertThrowsError(try FinanceDeletionService.deleteCategory(uncategorized, in: context))
    }

    // MARK: - Obligations

    func testDeleteAndRestoreObligation() throws {
        let context = makeContext()
        let dueDate = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 20))!
        let obligation = FinanceObligation(title: "Rent", amount: 3000, dueDate: dueDate)
        context.insert(obligation)
        try context.save()

        let obligationID = obligation.id
        let snapshot = FinanceDeletionService.deleteObligation(obligation, in: context)
        XCTAssertTrue(allObligations(context).isEmpty)

        try FinanceDeletionService.restore(snapshot, in: context)
        let restored = allObligations(context).first
        XCTAssertEqual(restored?.id, obligationID)
        XCTAssertEqual(restored?.title, "Rent")
        XCTAssertEqual(restored?.amount, 3000)
        XCTAssertEqual(restored?.dueDate, dueDate)
    }

    func testMarkingObligationPaidCanBeUndone() throws {
        let context = makeContext()
        let obligation = FinanceObligation(title: "Internet", amount: 200)
        context.insert(obligation)
        try context.save()

        FinanceDeletionService.setObligationPaid(obligation, isPaid: true, in: context)
        XCTAssertTrue(allObligations(context).first?.isPaid ?? false)

        FinanceDeletionService.setObligationPaid(obligation, isPaid: false, in: context)
        XCTAssertFalse(allObligations(context).first?.isPaid ?? true)
    }

    // MARK: - Orphans

    func testDeletionNeverLeavesOrphanCategoryOrAccountReferences() throws {
        let context = makeContext()
        let source = FinanceAccount(name: "Cash", kind: .cash, initialBalance: 0)
        let destination = FinanceAccount(name: "Bank", kind: .bank, initialBalance: 0)
        let custom = FinanceCategory(key: "custom", nameAr: "مخصص", nameEn: "Custom", kind: .expense)
        let uncategorized = makeUncategorized(kind: .expense)
        context.insert(source)
        context.insert(destination)
        context.insert(custom)
        context.insert(uncategorized)

        let tx = FinanceTransaction(type: .expense, amount: 10, title: "Coffee", categoryID: custom.id, accountID: source.id)
        context.insert(tx)
        try context.save()

        let accountSnapshot = try FinanceDeletionService.deleteAccount(
            source,
            destination: destination,
            initialBalanceHandling: .discard,
            in: context
        )
        let categorySnapshot = try FinanceDeletionService.deleteCategory(custom, in: context)

        let accountIDs = Set(allAccounts(context).map(\.id))
        let categoryIDs = Set(allCategories(context).map(\.id))
        for transaction in allTransactions(context) {
            if let accountID = transaction.accountID { XCTAssertTrue(accountIDs.contains(accountID)) }
            if let targetAccountID = transaction.targetAccountID { XCTAssertTrue(accountIDs.contains(targetAccountID)) }
            if let categoryID = transaction.categoryID { XCTAssertTrue(categoryIDs.contains(categoryID)) }
        }

        try FinanceDeletionService.restore(categorySnapshot, in: context)
        try FinanceDeletionService.restore(accountSnapshot, in: context)

        XCTAssertEqual(tx.categoryID, custom.id)
        XCTAssertEqual(tx.accountID, source.id)
    }
}
