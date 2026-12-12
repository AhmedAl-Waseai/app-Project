import Foundation

/// نوع الكيان المالي الذي حُذف، لمعرفة ما يجب إعادته عند التراجع.
nonisolated enum FinanceDeletionKind: String, Codable, Sendable {
    case transaction
    case account
    case category
    case budget
    case obligation
    case recurringRule
    case debt
    case savingsGoal
}

/// كيف تُعالج الأرصدة الافتتاحية للحساب المحذوف عند نقل معاملاته.
nonisolated enum FinanceInitialBalanceHandling: String, Codable, CaseIterable, Identifiable, Sendable {
    /// تُضم إلى رصيد الحساب الهدف كمعاملة تسوية مؤكدة.
    case mergeIntoDestination
    /// تُتجاهل صراحةً بعد إعلام المستخدم.
    case discard

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .mergeIntoDestination:
            return isEnglish ? "Add opening balance to destination" : "ضمّ الرصيد الافتتاحي إلى الحساب الهدف"
        case .discard:
            return isEnglish ? "Discard opening balance" : "تجاهل الرصيد الافتتاحي"
        }
    }
}

/// لقطة كاملة قابلة للترميز لكل عملية حذف مالي، تعيد الوضع كما كان بالمعرفات نفسها.
nonisolated struct DeletedFinanceSnapshot: Codable, Identifiable, Sendable {
    let id: UUID
    let kind: FinanceDeletionKind
    let label: String
    let deletedAt: Date

    var transaction: DeletedFinanceTransactionRecord?
    var account: DeletedFinanceAccountRecord?
    var category: DeletedFinanceCategoryRecord?
    var budget: DeletedFinanceBudgetRecord?
    var obligation: DeletedFinanceObligationRecord?
    var recurringRule: DeletedFinanceRecurringRuleRecord?
    var debt: DeletedFinanceDebtRecord?
    var savingsGoal: DeletedFinanceSavingsGoalRecord?
    /// F3: التزام كان مرتبطاً بمعاملة محذوفة، لاستعادة الربط والحالة مع التراجع.
    var linkedObligation: DeletedFinanceObligationLinkRecord?

    init(
        kind: FinanceDeletionKind,
        label: String,
        transaction: DeletedFinanceTransactionRecord? = nil,
        account: DeletedFinanceAccountRecord? = nil,
        category: DeletedFinanceCategoryRecord? = nil,
        budget: DeletedFinanceBudgetRecord? = nil,
        obligation: DeletedFinanceObligationRecord? = nil,
        recurringRule: DeletedFinanceRecurringRuleRecord? = nil,
        debt: DeletedFinanceDebtRecord? = nil,
        savingsGoal: DeletedFinanceSavingsGoalRecord? = nil,
        linkedObligation: DeletedFinanceObligationLinkRecord? = nil
    ) {
        self.id = UUID()
        self.kind = kind
        self.label = label
        self.deletedAt = .now
        self.transaction = transaction
        self.account = account
        self.category = category
        self.budget = budget
        self.obligation = obligation
        self.recurringRule = recurringRule
        self.debt = debt
        self.savingsGoal = savingsGoal
        self.linkedObligation = linkedObligation
    }
}

/// ربط الالتزام بمعاملة الدفع قبل حذف المعاملة، لاستعادته عند التراجع.
nonisolated struct DeletedFinanceObligationLinkRecord: Codable, Sendable {
    let obligationID: UUID
    let wasPaid: Bool
    let paidTransactionID: UUID?
}

nonisolated struct DeletedFinanceTransactionRecord: Codable, Sendable {
    let id: UUID
    let typeRaw: String
    let statusRaw: String
    let amount: Double
    let date: Date
    let dayKey: String
    let title: String
    let notes: String
    let categoryID: UUID?
    let subcategoryName: String
    let accountID: UUID?
    let targetAccountID: UUID?
    let workType: String
    let jobsCount: Int?
    let hoursWorked: Double?
    let wasAutoCategorized: Bool
    let recurringRuleID: UUID?
    let generatedKey: String?
    let createdAt: Date
    let updatedAt: Date

    init(_ transaction: FinanceTransaction) {
        self.id = transaction.id
        self.typeRaw = transaction.typeRaw
        self.statusRaw = transaction.statusRaw
        self.amount = transaction.amount
        self.date = transaction.date
        self.dayKey = transaction.dayKey
        self.title = transaction.title
        self.notes = transaction.notes
        self.categoryID = transaction.categoryID
        self.subcategoryName = transaction.subcategoryName
        self.accountID = transaction.accountID
        self.targetAccountID = transaction.targetAccountID
        self.workType = transaction.workType
        self.jobsCount = transaction.jobsCount
        self.hoursWorked = transaction.hoursWorked
        self.wasAutoCategorized = transaction.wasAutoCategorized
        self.recurringRuleID = transaction.recurringRuleID
        self.generatedKey = transaction.generatedKey
        self.createdAt = transaction.createdAt
        self.updatedAt = transaction.updatedAt
    }

    var transaction: FinanceTransaction {
        FinanceTransaction(
            id: id,
            type: FinanceTransactionType(rawValue: typeRaw) ?? .expense,
            status: FinanceConfirmationStatus(rawValue: statusRaw) ?? .confirmed,
            amount: amount,
            date: date,
            dayKey: dayKey,
            title: title,
            notes: notes,
            categoryID: categoryID,
            subcategoryName: subcategoryName,
            accountID: accountID,
            targetAccountID: targetAccountID,
            workType: workType,
            jobsCount: jobsCount,
            hoursWorked: hoursWorked,
            wasAutoCategorized: wasAutoCategorized,
            recurringRuleID: recurringRuleID,
            generatedKey: generatedKey ?? "",
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

/// يحفظ وجهتي معاملة كانت مرتبطة بالحساب المحذوف لإعادتها كما كانت.
nonisolated struct DeletedFinanceTransactionAnchor: Codable, Sendable {
    let transactionID: UUID
    let accountID: UUID?
    let targetAccountID: UUID?
}

nonisolated struct DeletedFinanceAccountRecord: Codable, Sendable {
    let id: UUID
    let name: String
    let kindRaw: String
    let initialBalance: Double
    let isArchived: Bool
    let sortOrder: Int
    let createdAt: Date
    let movedTransactions: [DeletedFinanceTransactionAnchor]
    /// معاملة التسوية التي أُنشئت عند ضم الرصيد الافتتاحي (إن وجدت).
    let adjustmentTransactionID: UUID?

    init(
        _ account: FinanceAccount,
        movedTransactions: [DeletedFinanceTransactionAnchor],
        adjustmentTransactionID: UUID?
    ) {
        self.id = account.id
        self.name = account.name
        self.kindRaw = account.kindRaw
        self.initialBalance = account.initialBalance
        self.isArchived = account.isArchived
        self.sortOrder = account.sortOrder
        self.createdAt = account.createdAt
        self.movedTransactions = movedTransactions
        self.adjustmentTransactionID = adjustmentTransactionID
    }

    var account: FinanceAccount {
        FinanceAccount(
            id: id,
            name: name,
            kind: FinanceAccountKind(rawValue: kindRaw) ?? .cash,
            initialBalance: initialBalance,
            isArchived: isArchived,
            sortOrder: sortOrder,
            createdAt: createdAt
        )
    }
}

nonisolated struct DeletedFinanceRuleRecord: Codable, Sendable {
    let id: UUID
    let normalizedKeyword: String
    let categoryID: UUID
    let transactionTypeRaw: String
    let hitCount: Int
    let updatedAt: Date

    init(_ rule: FinanceCategorizationRule) {
        self.id = rule.id
        self.normalizedKeyword = rule.normalizedKeyword
        self.categoryID = rule.categoryID
        self.transactionTypeRaw = rule.transactionTypeRaw
        self.hitCount = rule.hitCount
        self.updatedAt = rule.updatedAt
    }

    var rule: FinanceCategorizationRule {
        FinanceCategorizationRule(
            id: id,
            normalizedKeyword: normalizedKeyword,
            categoryID: categoryID,
            transactionType: FinanceTransactionType(rawValue: transactionTypeRaw) ?? .expense,
            hitCount: hitCount,
            updatedAt: updatedAt
        )
    }
}

nonisolated struct DeletedFinanceBudgetRecord: Codable, Sendable {
    let id: UUID
    let categoryID: UUID
    let monthlyLimit: Double
    let isEnabled: Bool
    let updatedAt: Date

    init(_ budget: FinanceBudget) {
        self.id = budget.id
        self.categoryID = budget.categoryID
        self.monthlyLimit = budget.monthlyLimit
        self.isEnabled = budget.isEnabled
        self.updatedAt = budget.updatedAt
    }

    var budget: FinanceBudget {
        FinanceBudget(
            id: id,
            categoryID: categoryID,
            monthlyLimit: monthlyLimit,
            isEnabled: isEnabled,
            updatedAt: updatedAt
        )
    }
}

nonisolated struct DeletedFinanceCategoryRecord: Codable, Sendable {
    let id: UUID
    let key: String
    let nameAr: String
    let nameEn: String
    let kindRaw: String
    let icon: String
    let colorName: String
    let parentCategoryID: UUID?
    let keywords: [String]
    let isSystem: Bool
    let isUncategorized: Bool
    let sortOrder: Int
    let createdAt: Date
    /// كل معاملة نُقلت إلى «غير مصنّف» عند الحذف، لإعادتها لتصنيفها الأصلي.
    let movedTransactionIDs: [UUID]
    let budgets: [DeletedFinanceBudgetRecord]
    let rules: [DeletedFinanceRuleRecord]

    init(
        _ category: FinanceCategory,
        movedTransactionIDs: [UUID],
        budgets: [DeletedFinanceBudgetRecord],
        rules: [DeletedFinanceRuleRecord]
    ) {
        self.id = category.id
        self.key = category.key
        self.nameAr = category.nameAr
        self.nameEn = category.nameEn
        self.kindRaw = category.kindRaw
        self.icon = category.icon
        self.colorName = category.colorName
        self.parentCategoryID = category.parentCategoryID
        self.keywords = category.keywords
        self.isSystem = category.isSystem
        self.isUncategorized = category.isUncategorized
        self.sortOrder = category.sortOrder
        self.createdAt = category.createdAt
        self.movedTransactionIDs = movedTransactionIDs
        self.budgets = budgets
        self.rules = rules
    }

    var category: FinanceCategory {
        FinanceCategory(
            id: id,
            key: key,
            nameAr: nameAr,
            nameEn: nameEn,
            kind: FinanceTransactionType(rawValue: kindRaw) ?? .expense,
            icon: icon,
            colorName: colorName,
            parentCategoryID: parentCategoryID,
            keywords: keywords,
            isSystem: isSystem,
            isUncategorized: isUncategorized,
            sortOrder: sortOrder,
            createdAt: createdAt
        )
    }
}

nonisolated struct DeletedFinanceObligationRecord: Codable, Sendable {
    let id: UUID
    let title: String
    let amount: Double
    let dueDate: Date
    let categoryID: UUID?
    let isPaid: Bool
    let createdAt: Date
    let paidTransactionID: UUID?
    let accountID: UUID?
    let recurrenceRaw: String
    let recurrenceAnchorDay: Int
    let generatedFromID: UUID?

    init(_ obligation: FinanceObligation) {
        self.id = obligation.id
        self.title = obligation.title
        self.amount = obligation.amount
        self.dueDate = obligation.dueDate
        self.categoryID = obligation.categoryID
        self.isPaid = obligation.isPaid
        self.createdAt = obligation.createdAt
        self.paidTransactionID = obligation.paidTransactionID
        self.accountID = obligation.accountID
        self.recurrenceRaw = obligation.recurrenceRaw
        self.recurrenceAnchorDay = obligation.recurrenceAnchorDay
        self.generatedFromID = obligation.generatedFromID
    }

    var obligation: FinanceObligation {
        FinanceObligation(
            id: id,
            title: title,
            amount: amount,
            dueDate: dueDate,
            categoryID: categoryID,
            isPaid: isPaid,
            createdAt: createdAt,
            paidTransactionID: paidTransactionID,
            accountID: accountID,
            recurrence: FinanceObligationRecurrence(rawValue: recurrenceRaw) ?? .none,
            recurrenceAnchorDay: recurrenceAnchorDay,
            generatedFromID: generatedFromID
        )
    }
}

/// بصمة حقول الالتزام المولَّد، لنتأكد أنه لم يُلمس قبل حذفه عند التراجع.
nonisolated struct FinanceObligationFingerprint: Codable, Equatable, Sendable {
    let title: String
    let amount: Double
    let dueDate: Date
    let categoryID: UUID?
    let accountID: UUID?
    let recurrenceRaw: String
    let recurrenceAnchorDay: Int

    init(_ obligation: FinanceObligation) {
        self.title = obligation.title
        self.amount = obligation.amount
        self.dueDate = obligation.dueDate
        self.categoryID = obligation.categoryID
        self.accountID = obligation.accountID
        self.recurrenceRaw = obligation.recurrenceRaw
        self.recurrenceAnchorDay = obligation.recurrenceAnchorDay
    }

    func matches(_ obligation: FinanceObligation) -> Bool {
        title == obligation.title
            && abs(amount - obligation.amount) < 0.0001
            && dueDate == obligation.dueDate
            && categoryID == obligation.categoryID
            && accountID == obligation.accountID
            && recurrenceRaw == obligation.recurrenceRaw
            && recurrenceAnchorDay == obligation.recurrenceAnchorDay
    }
}

/// لقطة دفع التزام قابلة للترميز: تعيد حذف المعاملة والالتزام التالي وتفكّ الحالة.
nonisolated struct FinanceObligationPaymentSnapshot: Codable, Sendable {
    let obligationID: UUID
    let transactionID: UUID?
    let previousIsPaid: Bool
    let previousPaidTransactionID: UUID?
    let generatedNextObligationID: UUID?
    let generatedNextFingerprint: FinanceObligationFingerprint?
}

/// نتيجة الدفع: لقطة للتراجع عند الإنشاء، أو nil عند الدفع المكرر (idempotent).
nonisolated struct FinanceObligationPaymentResult: Sendable {
    let snapshot: FinanceObligationPaymentSnapshot?
    let didCreateTransaction: Bool
}

/// لقطة تغيير حالة معاملة (تأكيد معاملة قديمة غير مؤكدة)، تعيد الحالة السابقة بالمعرّف نفسه.
nonisolated struct FinanceTransactionStatusSnapshot: Codable, Sendable {
    let transactionID: UUID
    let previousStatusRaw: String
}

// MARK: - Previews (Plan)

nonisolated struct FinanceTransactionDeletionPlan {
    let transactionID: UUID
    let title: String
    let amount: Double
    let status: FinanceConfirmationStatus
    /// هل يؤثر حذفها في الرصيد الفعلي (أي أنها مؤكدة)؟
    let affectsCurrentBalance: Bool
}

nonisolated struct FinanceAccountDeletionPlan {
    let accountID: UUID
    let accountName: String
    let transactionCount: Int
    let transferCount: Int
    let currentBalance: Double
    let initialBalance: Double

    var hasTransactions: Bool { transactionCount > 0 }
    var needsInitialBalanceDecision: Bool { abs(initialBalance) > 0.0001 }
}

nonisolated struct FinanceAccountTransferPreview {
    let destinationAccountID: UUID
    let movedTransactionCount: Int
    let conflictingTransferCount: Int
    let destinationBalanceBefore: Double
    let destinationBalanceAfter: Double

    var canProceed: Bool { conflictingTransferCount == 0 }
}

nonisolated struct FinanceCategoryDeletionPlan {
    enum Blocker: Equatable {
        case systemCategory
        case uncategorizedCategory
        case hasSubcategories(Int)

        var message: String {
            let isEnglish = AppLanguage.current() == .english
            switch self {
            case .systemCategory:
                return isEnglish ? "System categories cannot be deleted." : "لا يمكن حذف تصنيفات النظام الأساسية."
            case .uncategorizedCategory:
                return isEnglish ? "The Uncategorized category cannot be deleted." : "لا يمكن حذف تصنيف «غير مصنّف»."
            case .hasSubcategories(let count):
                return isEnglish
                    ? "This category has \(count) subcategory(ies). Move or delete them first."
                    : "لهذا التصنيف \(count) تصنيف فرعي. انقلها أو احذفها أولاً."
            }
        }
    }

    let categoryID: UUID
    let categoryName: String
    let transactionCount: Int
    let budgetCount: Int
    let ruleCount: Int
    let subcategoryCount: Int
    let blocker: Blocker?

    var canDelete: Bool { blocker == nil }
}

// MARK: - F4–F6 Deletion Snapshots

nonisolated struct DeletedFinanceRecurringRuleRecord: Codable, Sendable {
    let id: UUID
    let title: String
    let amount: Double
    let typeRaw: String
    let categoryID: UUID?
    let accountID: UUID?
    let targetAccountID: UUID?
    let frequencyRaw: String
    let anchorDay: Int
    let startDate: Date
    let endDate: Date?
    let lastGeneratedDayKey: String
    let requiresConfirmation: Bool
    let isEnabled: Bool
    let createdAt: Date
    let deletedTransactions: [DeletedFinanceTransactionRecord]

    init(_ rule: FinanceRecurringRule, deletedTransactions: [DeletedFinanceTransactionRecord] = []) {
        self.id = rule.id
        self.title = rule.title
        self.amount = rule.amount
        self.typeRaw = rule.typeRaw
        self.categoryID = rule.categoryID
        self.accountID = rule.accountID
        self.targetAccountID = rule.targetAccountID
        self.frequencyRaw = rule.frequencyRaw
        self.anchorDay = rule.anchorDay
        self.startDate = rule.startDate
        self.endDate = rule.endDate
        self.lastGeneratedDayKey = rule.lastGeneratedDayKey
        self.requiresConfirmation = rule.requiresConfirmation
        self.isEnabled = rule.isEnabled
        self.createdAt = rule.createdAt
        self.deletedTransactions = deletedTransactions
    }

    var rule: FinanceRecurringRule {
        FinanceRecurringRule(
            id: id,
            title: title,
            amount: amount,
            type: FinanceTransactionType(rawValue: typeRaw) ?? .expense,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            frequency: FinanceRecurringFrequency(rawValue: frequencyRaw) ?? .monthly,
            anchorDay: anchorDay,
            startDate: startDate,
            endDate: endDate,
            lastGeneratedDayKey: lastGeneratedDayKey,
            requiresConfirmation: requiresConfirmation,
            isEnabled: isEnabled,
            createdAt: createdAt
        )
    }
}

nonisolated struct DeletedFinanceDebtPaymentRecord: Codable, Sendable {
    let id: UUID
    let debtID: UUID
    let amount: Double
    let date: Date
    let accountID: UUID?
    let transactionID: UUID?
    let notes: String

    init(_ payment: FinanceDebtPayment) {
        self.id = payment.id
        self.debtID = payment.debtID
        self.amount = payment.amount
        self.date = payment.date
        self.accountID = payment.accountID
        self.transactionID = payment.transactionID
        self.notes = payment.notes
    }

    var payment: FinanceDebtPayment {
        FinanceDebtPayment(
            id: id,
            debtID: debtID,
            amount: amount,
            date: date,
            accountID: accountID,
            transactionID: transactionID,
            notes: notes
        )
    }
}

nonisolated struct DeletedFinanceDebtRecord: Codable, Sendable {
    let id: UUID
    let personName: String
    let directionRaw: String
    let principal: Double
    let dueDate: Date?
    let notes: String
    let isSettled: Bool
    let createdAt: Date
    let payments: [DeletedFinanceDebtPaymentRecord]

    init(_ debt: FinanceDebt, payments: [FinanceDebtPayment]) {
        self.id = debt.id
        self.personName = debt.personName
        self.directionRaw = debt.directionRaw
        self.principal = debt.principal
        self.dueDate = debt.dueDate
        self.notes = debt.notes
        self.isSettled = debt.isSettled
        self.createdAt = debt.createdAt
        self.payments = payments.map(DeletedFinanceDebtPaymentRecord.init)
    }

    var debt: FinanceDebt {
        FinanceDebt(
            id: id,
            personName: personName,
            direction: FinanceDebtDirection(rawValue: directionRaw) ?? .owedToMe,
            principal: principal,
            dueDate: dueDate,
            notes: notes,
            isSettled: isSettled,
            createdAt: createdAt
        )
    }
}

nonisolated struct DeletedFinanceSavingsGoalRecord: Codable, Sendable {
    let id: UUID
    let title: String
    let targetAmount: Double
    let targetDate: Date?
    let linkedAccountID: UUID?
    let manualSaved: Double
    let createdAt: Date
    let isCompleted: Bool

    init(_ goal: FinanceSavingsGoal) {
        self.id = goal.id
        self.title = goal.title
        self.targetAmount = goal.targetAmount
        self.targetDate = goal.targetDate
        self.linkedAccountID = goal.linkedAccountID
        self.manualSaved = goal.manualSaved
        self.createdAt = goal.createdAt
        self.isCompleted = goal.isCompleted
    }

    var goal: FinanceSavingsGoal {
        FinanceSavingsGoal(
            id: id,
            title: title,
            targetAmount: targetAmount,
            targetDate: targetDate,
            linkedAccountID: linkedAccountID,
            manualSaved: manualSaved,
            createdAt: createdAt,
            isCompleted: isCompleted
        )
    }
}

