import Foundation
import SwiftData

/// أخطاء الحذف المالي، برسائل عربية/إنجليزية جاهزة للعرض.
nonisolated enum FinanceDeletionError: LocalizedError, Equatable {
    case accountHasTransactions(Int)
    case transferWouldBecomeSameAccount(Int)
    case invalidDestination
    case missingDestinationForInitialBalance
    case categoryHasSubcategories(Int)
    case systemCategory
    case uncategorizedCategory
    case uncategorizedTargetMissing
    case invalidSnapshot
    case transactionMissing
    case noPaymentAccount
    case invalidPaymentAmount
    case obligationMissing

    var errorDescription: String? {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .accountHasTransactions(let count):
            return isEnglish
                ? "This account has \(count) transaction(s). Archive it or move its transactions to another account first."
                : "هذا الحساب مرتبط بـ \(count) معاملة. أرشفه أو انقل معاملاته إلى حساب آخر أولاً."
        case .transferWouldBecomeSameAccount(let count):
            return isEnglish
                ? "\(count) transfer(s) would become a transfer between the same account. Choose another destination."
                : "\(count) تحويل سيصبح بين الحساب ونفسه. اختر حساباً آخر."
        case .invalidDestination:
            return isEnglish ? "Choose a different destination account." : "اختر حساباً هدفاً مختلفاً."
        case .missingDestinationForInitialBalance:
            return isEnglish
                ? "Choose a destination account to merge the opening balance into, or discard it explicitly."
                : "اختر حساباً هدفاً لضمّ الرصيد الافتتاحي إليه، أو اختر تجاهله صراحةً."
        case .categoryHasSubcategories(let count):
            return isEnglish
                ? "This category has \(count) subcategory(ies). Move or delete them first."
                : "لهذا التصنيف \(count) تصنيف فرعي. انقلها أو احذفها أولاً."
        case .systemCategory:
            return isEnglish ? "System categories cannot be deleted." : "لا يمكن حذف تصنيفات النظام الأساسية."
        case .uncategorizedCategory:
            return isEnglish ? "The Uncategorized category cannot be deleted." : "لا يمكن حذف تصنيف «غير مصنّف»."
        case .uncategorizedTargetMissing:
            return isEnglish
                ? "The Uncategorized category for this type is missing, so transactions cannot be moved."
                : "تصنيف «غير مصنّف» المناسب لهذا النوع غير موجود، لذا لا يمكن نقل المعاملات."
        case .invalidSnapshot:
            return isEnglish ? "The deletion snapshot is incomplete." : "لقطة الحذف غير مكتملة."
        case .transactionMissing:
            return isEnglish
                ? "The transaction no longer exists, so its previous status cannot be restored."
                : "المعاملة لم تعد موجودة، لذا لا يمكن استعادة حالتها السابقة."
        case .noPaymentAccount:
            return isEnglish
                ? "No active account exists. Create an account before paying this obligation."
                : "لا يوجد حساب نشط. أنشئ حساباً قبل دفع هذا الالتزام."
        case .invalidPaymentAmount:
            return isEnglish
                ? "The payment amount must be greater than zero."
                : "مبلغ الدفع يجب أن يكون أكبر من صفر."
        case .obligationMissing:
            return isEnglish
                ? "The obligation no longer exists."
                : "الالتزام لم يعد موجوداً."
        }
    }
}

/// كل منطق الحذف والتراجع المالي، منفصل تماماً عن الواجهة وقابل للاختبار.
@MainActor
enum FinanceDeletionService {

    // MARK: - Transactions

    static func planTransactionDeletion(_ transaction: FinanceTransaction) -> FinanceTransactionDeletionPlan {
        FinanceTransactionDeletionPlan(
            transactionID: transaction.id,
            title: transaction.title,
            amount: transaction.amount,
            status: transaction.status,
            affectsCurrentBalance: transaction.status == .confirmed
        )
    }

    @discardableResult
    static func deleteTransaction(
        _ transaction: FinanceTransaction,
        in context: ModelContext
    ) -> DeletedFinanceSnapshot {
        let record = DeletedFinanceTransactionRecord(transaction)
        let obligations = fetchAll(FinanceObligation.self, in: context)
        var link: DeletedFinanceObligationLinkRecord?
        if let linked = obligations.first(where: { $0.paidTransactionID == transaction.id }) {
            link = DeletedFinanceObligationLinkRecord(
                obligationID: linked.id,
                wasPaid: linked.isPaid,
                paidTransactionID: linked.paidTransactionID
            )
            linked.isPaid = false
            linked.paidTransactionID = nil
        }
        context.delete(transaction)
        do {
            try context.save()
        } catch {
            context.rollback()
        }
        return DeletedFinanceSnapshot(
            kind: .transaction,
            label: record.title,
            transaction: record,
            linkedObligation: link
        )
    }

    // MARK: - Transaction Status

    /// يؤكد معاملة قديمة غير مؤكدة (مصروف/تحويل/دخل) ويعيد لقطة بالحالة السابقة للتراجع.
    @discardableResult
    static func confirmTransaction(
        _ transaction: FinanceTransaction,
        in context: ModelContext
    ) -> FinanceTransactionStatusSnapshot {
        let snapshot = FinanceTransactionStatusSnapshot(
            transactionID: transaction.id,
            previousStatusRaw: transaction.statusRaw
        )
        transaction.status = .confirmed
        transaction.updatedAt = .now
        try? context.save()
        return snapshot
    }

    /// يعيد حالة المعاملة السابقة بالمعرّف نفسه.
    static func restoreTransactionStatus(
        _ snapshot: FinanceTransactionStatusSnapshot,
        in context: ModelContext
    ) throws {
        let transactions = fetchAll(FinanceTransaction.self, in: context)
        guard let transaction = transactions.first(where: { $0.id == snapshot.transactionID }) else {
            throw FinanceDeletionError.transactionMissing
        }
        transaction.statusRaw = snapshot.previousStatusRaw
        transaction.updatedAt = .now
        try context.save()
    }

    // MARK: - Accounts

    static func planAccountDeletion(
        _ account: FinanceAccount,
        transactions: [FinanceTransaction]
    ) -> FinanceAccountDeletionPlan {
        let affected = transactions.filter {
            $0.accountID == account.id || $0.targetAccountID == account.id
        }
        let transferCount = affected.filter { $0.type == .transfer }.count
        return FinanceAccountDeletionPlan(
            accountID: account.id,
            accountName: account.name,
            transactionCount: affected.count,
            transferCount: transferCount,
            currentBalance: FinanceStoreService.currentBalance(for: account, transactions: transactions),
            initialBalance: account.initialBalance
        )
    }

    static func previewAccountTransfer(
        _ account: FinanceAccount,
        destination: FinanceAccount,
        initialBalanceHandling: FinanceInitialBalanceHandling,
        transactions: [FinanceTransaction]
    ) -> FinanceAccountTransferPreview {
        let affected = transactions.filter {
            $0.accountID == account.id || $0.targetAccountID == account.id
        }
        let conflicts = conflictCount(in: affected, source: account, destination: destination)

        var delta = 0.0
        for tx in affected where tx.status == .confirmed {
            switch tx.type {
            case .income:
                if tx.accountID == account.id { delta += tx.amount }
            case .expense:
                if tx.accountID == account.id { delta -= tx.amount }
            case .transfer:
                if tx.accountID == account.id { delta -= tx.amount }
                if tx.targetAccountID == account.id { delta += tx.amount }
            }
        }
        if initialBalanceHandling == .mergeIntoDestination {
            delta += account.initialBalance
        }

        let before = FinanceStoreService.currentBalance(for: destination, transactions: transactions)
        return FinanceAccountTransferPreview(
            destinationAccountID: destination.id,
            movedTransactionCount: affected.count,
            conflictingTransferCount: conflicts,
            destinationBalanceBefore: before,
            destinationBalanceAfter: before + delta
        )
    }

    static func archiveAccount(_ account: FinanceAccount, in context: ModelContext) {
        account.isArchived = true
        try? context.save()
    }

    /// يحذف حساباً بعد إعادة توجيه معاملاته إلى حساب هدف (أو مباشرة إن لم تكن له معاملات).
    /// - Parameter initialBalanceHandling: كيف يُعالج الرصيد الافتتاحي، ولا يُسقط بصمت.
    @discardableResult
    static func deleteAccount(
        _ account: FinanceAccount,
        destination: FinanceAccount?,
        initialBalanceHandling: FinanceInitialBalanceHandling,
        in context: ModelContext
    ) throws -> DeletedFinanceSnapshot {
        let allTransactions = fetchAll(FinanceTransaction.self, in: context)
        let affected = allTransactions.filter {
            $0.accountID == account.id || $0.targetAccountID == account.id
        }

        if let destination {
            guard destination.id != account.id else { throw FinanceDeletionError.invalidDestination }
        }

        if !affected.isEmpty && destination == nil {
            throw FinanceDeletionError.accountHasTransactions(affected.count)
        }

        if abs(account.initialBalance) > 0.0001,
           initialBalanceHandling == .mergeIntoDestination,
           destination == nil {
            throw FinanceDeletionError.missingDestinationForInitialBalance
        }

        if let destination {
            let conflicts = conflictCount(in: affected, source: account, destination: destination)
            if conflicts > 0 {
                throw FinanceDeletionError.transferWouldBecomeSameAccount(conflicts)
            }
        }

        let anchors = affected.map { tx in
            DeletedFinanceTransactionAnchor(
                transactionID: tx.id,
                accountID: tx.accountID,
                targetAccountID: tx.targetAccountID
            )
        }

        if let destination {
            for tx in affected {
                if tx.accountID == account.id { tx.accountID = destination.id }
                if tx.targetAccountID == account.id { tx.targetAccountID = destination.id }
                tx.updatedAt = .now
            }
        }

        var adjustmentTransactionID: UUID?
        if let destination,
           initialBalanceHandling == .mergeIntoDestination,
           abs(account.initialBalance) > 0.0001 {
            let isEnglish = AppLanguage.current() == .english
            let adjustment = FinanceTransaction(
                type: account.initialBalance > 0 ? .income : .expense,
                status: .confirmed,
                amount: abs(account.initialBalance),
                date: account.createdAt,
                title: isEnglish
                    ? "Opening balance moved from \(account.name)"
                    : "رصيد افتتاحي منقول من \(account.name)",
                notes: isEnglish
                    ? "Adjustment created while deleting the account."
                    : "تسوية أُنشئت عند حذف الحساب.",
                accountID: destination.id
            )
            context.insert(adjustment)
            adjustmentTransactionID = adjustment.id
        }

        let record = DeletedFinanceAccountRecord(
            account,
            movedTransactions: anchors,
            adjustmentTransactionID: adjustmentTransactionID
        )
        context.delete(account)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .account, label: record.name, account: record)
    }

    // MARK: - Categories

    static func planCategoryDeletion(
        _ category: FinanceCategory,
        transactions: [FinanceTransaction],
        categories: [FinanceCategory],
        budgets: [FinanceBudget],
        rules: [FinanceCategorizationRule]
    ) -> FinanceCategoryDeletionPlan {
        let subcategoryCount = categories.filter { $0.parentCategoryID == category.id }.count
        let blocker: FinanceCategoryDeletionPlan.Blocker?
        if category.isUncategorized {
            blocker = .uncategorizedCategory
        } else if category.isSystem {
            blocker = .systemCategory
        } else if subcategoryCount > 0 {
            blocker = .hasSubcategories(subcategoryCount)
        } else {
            blocker = nil
        }

        return FinanceCategoryDeletionPlan(
            categoryID: category.id,
            categoryName: category.displayName,
            transactionCount: transactions.filter { $0.categoryID == category.id }.count,
            budgetCount: budgets.filter { $0.categoryID == category.id }.count,
            ruleCount: rules.filter { $0.categoryID == category.id }.count,
            subcategoryCount: subcategoryCount,
            blocker: blocker
        )
    }

    @discardableResult
    static func deleteCategory(
        _ category: FinanceCategory,
        in context: ModelContext
    ) throws -> DeletedFinanceSnapshot {
        let allTransactions = fetchAll(FinanceTransaction.self, in: context)
        let allCategories = fetchAll(FinanceCategory.self, in: context)
        let allBudgets = fetchAll(FinanceBudget.self, in: context)
        let allRules = fetchAll(FinanceCategorizationRule.self, in: context)

        let plan = planCategoryDeletion(
            category,
            transactions: allTransactions,
            categories: allCategories,
            budgets: allBudgets,
            rules: allRules
        )
        if let blocker = plan.blocker {
            switch blocker {
            case .systemCategory: throw FinanceDeletionError.systemCategory
            case .uncategorizedCategory: throw FinanceDeletionError.uncategorizedCategory
            case .hasSubcategories(let count): throw FinanceDeletionError.categoryHasSubcategories(count)
            }
        }

        guard let uncategorized = allCategories.first(where: {
            $0.isUncategorized && $0.kind == category.kind
        }) else {
            throw FinanceDeletionError.uncategorizedTargetMissing
        }

        let movedTransactions = allTransactions.filter { $0.categoryID == category.id }
        for tx in movedTransactions {
            tx.categoryID = uncategorized.id
            tx.updatedAt = .now
        }

        let relatedBudgets = allBudgets.filter { $0.categoryID == category.id }
        let relatedRules = allRules.filter { $0.categoryID == category.id }
        for budget in relatedBudgets { context.delete(budget) }
        for rule in relatedRules { context.delete(rule) }

        let record = DeletedFinanceCategoryRecord(
            category,
            movedTransactionIDs: movedTransactions.map(\.id),
            budgets: relatedBudgets.map(DeletedFinanceBudgetRecord.init),
            rules: relatedRules.map(DeletedFinanceRuleRecord.init)
        )
        context.delete(category)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .category, label: record.nameAr.isEmpty ? record.nameEn : record.nameAr, category: record)
    }

    // MARK: - Budgets

    @discardableResult
    static func deleteBudget(
        _ budget: FinanceBudget,
        in context: ModelContext
    ) -> DeletedFinanceSnapshot {
        let record = DeletedFinanceBudgetRecord(budget)
        context.delete(budget)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .budget, label: "", budget: record)
    }

    // MARK: - Obligations

    @discardableResult
    static func deleteObligation(
        _ obligation: FinanceObligation,
        in context: ModelContext
    ) -> DeletedFinanceSnapshot {
        let record = DeletedFinanceObligationRecord(obligation)
        context.delete(obligation)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .obligation, label: record.title, obligation: record)
    }

    static func setObligationPaid(
        _ obligation: FinanceObligation,
        isPaid: Bool,
        in context: ModelContext
    ) {
        obligation.isPaid = isPaid
        try? context.save()
    }

    /// يدفع التزاماً: ينشئ معاملة مصروف مؤكدة ويربطها، ويولّد التالي إن كان متكرراً.
    /// العملية تُحفظ دفعة واحدة؛ وأي فشل يترك كل شيء كما كان.
    /// idempotent: إن كان `paidTransactionID` يشير إلى معاملة موجودة فلا يُنشئ ثانية.
    static func payObligation(
        _ obligation: FinanceObligation,
        amount: Double,
        date: Date,
        accountID: UUID,
        in context: ModelContext
    ) throws -> FinanceObligationPaymentResult {
        guard amount > 0.0001 else { throw FinanceDeletionError.invalidPaymentAmount }

        let accounts = fetchAll(FinanceAccount.self, in: context)
        guard let account = accounts.first(where: { $0.id == accountID && !$0.isArchived }) else {
            throw FinanceDeletionError.noPaymentAccount
        }

        let transactions = fetchAll(FinanceTransaction.self, in: context)
        if let linkedID = obligation.paidTransactionID,
           transactions.contains(where: { $0.id == linkedID }) {
            return FinanceObligationPaymentResult(snapshot: nil, didCreateTransaction: false)
        }

        let categories = fetchAll(FinanceCategory.self, in: context)
        let preferredCategory = obligation.categoryID.flatMap { id in
            categories.first(where: { $0.id == id && $0.kind == .expense })
        }
        let uncategorized = categories.first(where: { $0.kind == .expense && $0.isUncategorized })
        let categoryID = preferredCategory?.id ?? uncategorized?.id

        let calendar = Calendar.gregorian()
        let now = Date.now
        let previousIsPaid = obligation.isPaid
        let previousPaidTransactionID = obligation.paidTransactionID

        var snapshot: FinanceObligationPaymentSnapshot?
        // كتلة واحدة: المعاملة + وسم الالتزام + توليد التالي تُحفظ دفعة واحدة أو تُلغى كلها.
        try context.transaction {
            let transaction = FinanceTransaction(
                type: .expense,
                status: .confirmed,
                amount: amount,
                date: date,
                dayKey: DayKey(date: date, timeZone: calendar.timeZone).rawValue,
                title: obligation.title,
                categoryID: categoryID,
                accountID: account.id,
                createdAt: now,
                updatedAt: now
            )
            context.insert(transaction)
            obligation.isPaid = true
            obligation.paidTransactionID = transaction.id

            var generatedNextID: UUID?
            var generatedFingerprint: FinanceObligationFingerprint?

            if obligation.recurrence != .none {
                let obligations = fetchAll(FinanceObligation.self, in: context)
                let alreadyGenerated = obligations.contains { $0.generatedFromID == obligation.id }
                if !alreadyGenerated {
                    let anchor = obligation.recurrenceAnchorDay > 0
                        ? obligation.recurrenceAnchorDay
                        : calendar.component(.day, from: obligation.dueDate)
                    if let nextDate = obligation.recurrence.nextDueDate(
                        after: obligation.dueDate,
                        anchorDay: anchor,
                        calendar: calendar
                    ) {
                        let next = FinanceObligation(
                            title: obligation.title,
                            amount: obligation.amount,
                            dueDate: nextDate,
                            categoryID: obligation.categoryID,
                            isPaid: false,
                            createdAt: now,
                            accountID: obligation.accountID,
                            recurrence: obligation.recurrence,
                            recurrenceAnchorDay: anchor,
                            generatedFromID: obligation.id
                        )
                        context.insert(next)
                        generatedNextID = next.id
                        generatedFingerprint = FinanceObligationFingerprint(next)
                    }
                }
            }

            snapshot = FinanceObligationPaymentSnapshot(
                obligationID: obligation.id,
                transactionID: transaction.id,
                previousIsPaid: previousIsPaid,
                previousPaidTransactionID: previousPaidTransactionID,
                generatedNextObligationID: generatedNextID,
                generatedNextFingerprint: generatedFingerprint
            )
        }

        guard let snapshot else { throw FinanceDeletionError.invalidSnapshot }
        return FinanceObligationPaymentResult(snapshot: snapshot, didCreateTransaction: true)
    }

    /// تراجع عن دفع التزام: يحذف المعاملة، يعيد الحالة السابقة، ويحذف التالي المولَّد إن لم يُلمس.
    static func undoObligationPayment(
        _ snapshot: FinanceObligationPaymentSnapshot,
        in context: ModelContext
    ) throws {
        try context.transaction {
            let obligations = fetchAll(FinanceObligation.self, in: context)
            let transactions = fetchAll(FinanceTransaction.self, in: context)

            if let transactionID = snapshot.transactionID,
               let transaction = transactions.first(where: { $0.id == transactionID }) {
                context.delete(transaction)
            }

            if let obligation = obligations.first(where: { $0.id == snapshot.obligationID }) {
                obligation.isPaid = snapshot.previousIsPaid
                obligation.paidTransactionID = snapshot.previousPaidTransactionID
            }

            if let nextID = snapshot.generatedNextObligationID,
               let fingerprint = snapshot.generatedNextFingerprint,
               let next = obligations.first(where: { $0.id == nextID }),
               !next.isPaid,
               next.paidTransactionID == nil,
               fingerprint.matches(next) {
                context.delete(next)
            }
        }
    }

    // MARK: - Recurring Rules, Debts & Savings Goals (F4–F6)

    @discardableResult
    static func deleteRecurringRule(
        _ rule: FinanceRecurringRule,
        deleteGeneratedTransactions: Bool,
        in context: ModelContext
    ) -> DeletedFinanceSnapshot {
        var deletedTxs: [DeletedFinanceTransactionRecord] = []
        if deleteGeneratedTransactions {
            let transactions = fetchAll(FinanceTransaction.self, in: context)
            let matching = transactions.filter { $0.recurringRuleID == rule.id }
            deletedTxs = matching.map(DeletedFinanceTransactionRecord.init)
            for tx in matching {
                context.delete(tx)
            }
        }
        let record = DeletedFinanceRecurringRuleRecord(rule, deletedTransactions: deletedTxs)
        context.delete(rule)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .recurringRule, label: record.title, recurringRule: record)
    }

    @discardableResult
    static func deleteDebt(
        _ debt: FinanceDebt,
        in context: ModelContext
    ) -> DeletedFinanceSnapshot {
        let payments = fetchAll(FinanceDebtPayment.self, in: context).filter { $0.debtID == debt.id }
        let record = DeletedFinanceDebtRecord(debt, payments: payments)
        for payment in payments {
            context.delete(payment)
        }
        context.delete(debt)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .debt, label: record.personName, debt: record)
    }

    @discardableResult
    static func deleteSavingsGoal(
        _ goal: FinanceSavingsGoal,
        in context: ModelContext
    ) -> DeletedFinanceSnapshot {
        let record = DeletedFinanceSavingsGoalRecord(goal)
        context.delete(goal)
        try? context.save()
        return DeletedFinanceSnapshot(kind: .savingsGoal, label: record.title, savingsGoal: record)
    }

    // MARK: - Restore

    static func restore(_ snapshot: DeletedFinanceSnapshot, in context: ModelContext) throws {
        switch snapshot.kind {
        case .transaction:
            guard let record = snapshot.transaction else { throw FinanceDeletionError.invalidSnapshot }
            context.insert(record.transaction)
            if let link = snapshot.linkedObligation {
                let obligations = fetchAll(FinanceObligation.self, in: context)
                if let obligation = obligations.first(where: { $0.id == link.obligationID }) {
                    obligation.isPaid = link.wasPaid
                    obligation.paidTransactionID = link.paidTransactionID ?? record.id
                }
            }
        case .account:
            guard let record = snapshot.account else { throw FinanceDeletionError.invalidSnapshot }
            restoreAccount(record, in: context)
        case .category:
            guard let record = snapshot.category else { throw FinanceDeletionError.invalidSnapshot }
            restoreCategory(record, in: context)
        case .budget:
            guard let record = snapshot.budget else { throw FinanceDeletionError.invalidSnapshot }
            context.insert(record.budget)
        case .obligation:
            guard let record = snapshot.obligation else { throw FinanceDeletionError.invalidSnapshot }
            context.insert(record.obligation)
        case .recurringRule:
            guard let record = snapshot.recurringRule else { throw FinanceDeletionError.invalidSnapshot }
            context.insert(record.rule)
            for txRecord in record.deletedTransactions {
                context.insert(txRecord.transaction)
            }
        case .debt:
            guard let record = snapshot.debt else { throw FinanceDeletionError.invalidSnapshot }
            context.insert(record.debt)
            for paymentRecord in record.payments {
                context.insert(paymentRecord.payment)
            }
        case .savingsGoal:
            guard let record = snapshot.savingsGoal else { throw FinanceDeletionError.invalidSnapshot }
            context.insert(record.goal)
        }
        try context.save()
    }

    private static func restoreAccount(_ record: DeletedFinanceAccountRecord, in context: ModelContext) {
        context.insert(record.account)
        let transactions = fetchAll(FinanceTransaction.self, in: context)
        for anchor in record.movedTransactions {
            guard let tx = transactions.first(where: { $0.id == anchor.transactionID }) else { continue }
            tx.accountID = anchor.accountID
            tx.targetAccountID = anchor.targetAccountID
            tx.updatedAt = .now
        }
        if let adjustmentID = record.adjustmentTransactionID,
           let adjustment = transactions.first(where: { $0.id == adjustmentID }) {
            context.delete(adjustment)
        }
    }

    private static func restoreCategory(_ record: DeletedFinanceCategoryRecord, in context: ModelContext) {
        context.insert(record.category)
        for budget in record.budgets { context.insert(budget.budget) }
        for rule in record.rules { context.insert(rule.rule) }

        let transactions = fetchAll(FinanceTransaction.self, in: context)
        let movedIDs = Set(record.movedTransactionIDs)
        for tx in transactions where movedIDs.contains(tx.id) {
            tx.categoryID = record.id
            tx.updatedAt = .now
        }
    }

    // MARK: - Diagnostics

    /// معاملات يتيمة (يشير تصنيفها إلى تصنيف غير موجود). لا تُلمس، تُعرض فقط للتشخيص.
    static func orphanTransactionCount(
        transactions: [FinanceTransaction],
        categories: [FinanceCategory]
    ) -> Int {
        let known = Set(categories.map(\.id))
        return transactions.filter { tx in
            guard tx.type != .transfer, let categoryID = tx.categoryID else { return false }
            return !known.contains(categoryID)
        }.count
    }

    /// معاملات مصروف/تحويل غير مؤكدة موجودة أصلاً، لتنبيه المستخدم أن القاعدة الجديدة تستثنيها من الأرصدة.
    static func unconfirmedExpenseOrTransferCount(transactions: [FinanceTransaction]) -> Int {
        transactions.filter {
            $0.status != .confirmed && ($0.type == .expense || $0.type == .transfer)
        }.count
    }

    // MARK: - Helpers

    private static func conflictCount(
        in affected: [FinanceTransaction],
        source: FinanceAccount,
        destination: FinanceAccount
    ) -> Int {
        affected.filter { tx in
            guard tx.type == .transfer else { return false }
            let newSource = tx.accountID == source.id ? destination.id : tx.accountID
            let newTarget = tx.targetAccountID == source.id ? destination.id : tx.targetAccountID
            guard let newSource, let newTarget else { return false }
            return newSource == newTarget
        }.count
    }

    private static func fetchAll<T: PersistentModel>(_ type: T.Type, in context: ModelContext) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }
}
