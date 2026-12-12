import SwiftUI
import SwiftData

/// شاشة إعداد الملف المالي الشاملة: نمط الدخل، العملة، الحسابات، التصنيفات المخصصة، والميزانيات.
struct FinanceSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var budgets: [FinanceBudget]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query private var rules: [FinanceCategorizationRule]

    @AppStorage(AppSettingsKeys.financeIncomePattern) private var patternRaw = IncomePattern.variableDaily.rawValue
    @AppStorage(AppSettingsKeys.financeCurrencyCode) private var currencyCode = ""
    @AppStorage(AppSettingsKeys.financeHasCompletedSetup) private var hasCompletedSetup = false

    @State private var newAccountName = ""
    @State private var newAccountKind: FinanceAccountKind = .cash

    @State private var newCategoryName = ""
    @State private var newCategoryKind: FinanceTransactionType = .expense
    @State private var newCategoryKeywords = ""

    @State private var budgetCategoryID: UUID?
    @State private var budgetLimitText = ""

    @State private var pendingAccountDeletion: FinanceAccount?
    @State private var accountDeletionSheetAccount: FinanceAccount?
    @State private var pendingCategoryDeletion: FinanceCategory?
    @State private var categoryBlockMessage: String?
    @State private var pendingBudgetDeletion: FinanceBudget?
    @State private var undoNotice: FinanceUndoNotice?

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var selectedPattern: IncomePattern {
        IncomePattern(rawValue: patternRaw) ?? .variableDaily
    }

    private var customCategories: [FinanceCategory] {
        categories.filter { !$0.isSystem && !$0.isUncategorized }
    }

    private let currencyPresets = ["ر.ي", "ر.س", "د.إ", "$", "€"]

    var body: some View {
        NavigationStack {
            Form {
                incomePatternSection
                currencySection
                accountsSection
                budgetsSection
                customCategoriesSection
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Finance Setup" : "إعداد الملف المالي")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "تم") {
                        hasCompletedSetup = true
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.colorIdentity.accent)
                }
            }
            .confirmationDialog(
                isEnglish ? "Delete Account?" : "حذف الحساب؟",
                isPresented: Binding(
                    get: { pendingAccountDeletion != nil },
                    set: { if !$0 { pendingAccountDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingAccountDeletion
            ) { account in
                let plan = FinanceDeletionService.planAccountDeletion(account, transactions: transactions)
                if plan.hasTransactions {
                    Button(isEnglish ? "Archive Account" : "أرشفة الحساب") {
                        FinanceDeletionService.archiveAccount(account, in: context)
                        pendingAccountDeletion = nil
                    }
                    Button(isEnglish ? "Move Transactions, Then Delete" : "نقل المعاملات ثم الحذف", role: .destructive) {
                        accountDeletionSheetAccount = account
                        pendingAccountDeletion = nil
                    }
                } else {
                    Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                        if plan.needsInitialBalanceDecision {
                            accountDeletionSheetAccount = account
                        } else {
                            deleteAccountDirectly(account)
                        }
                        pendingAccountDeletion = nil
                    }
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { account in
                let plan = FinanceDeletionService.planAccountDeletion(account, transactions: transactions)
                Text(plan.hasTransactions
                    ? (isEnglish
                        ? "This account has \(plan.transactionCount) transaction(s) and cannot be deleted directly. Archive it or move its transactions first."
                        : "هذا الحساب مرتبط بـ \(plan.transactionCount) معاملة ولا يمكن حذفه مباشرة. أرشفه أو انقل معاملاته أولاً.")
                    : (isEnglish
                        ? (plan.needsInitialBalanceDecision
                            ? "This account has an opening balance of \(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance)). You will choose how to handle it before deletion. You can undo."
                            : "The account will be deleted. You can undo right after.")
                        : (plan.needsInitialBalanceDecision
                            ? "لهذا الحساب رصيد افتتاحي \(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance)). ستختار كيف يُعالج قبل الحذف. يمكنك التراجع."
                            : "سيُحذف الحساب. يمكنك التراجع مباشرةً بعد الحذف.")))
            }
            .confirmationDialog(
                isEnglish ? "Delete Category?" : "حذف التصنيف؟",
                isPresented: Binding(
                    get: { pendingCategoryDeletion != nil },
                    set: { if !$0 { pendingCategoryDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingCategoryDeletion
            ) { category in
                Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                    deleteCategory(category)
                    pendingCategoryDeletion = nil
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { category in
                let plan = FinanceDeletionService.planCategoryDeletion(
                    category,
                    transactions: transactions,
                    categories: categories,
                    budgets: budgets,
                    rules: rules
                )
                Text(isEnglish
                    ? "\(plan.transactionCount) transaction(s) will move to Uncategorized, \(plan.budgetCount) budget(s) and \(plan.ruleCount) rule(s) will be deleted. You can undo."
                    : "ستُنقل \(plan.transactionCount) معاملة إلى «غير مصنّف»، وستُحذف \(plan.budgetCount) ميزانية و\(plan.ruleCount) قاعدة. يمكنك التراجع.")
            }
            .confirmationDialog(
                isEnglish ? "Delete Budget?" : "حذف الميزانية؟",
                isPresented: Binding(
                    get: { pendingBudgetDeletion != nil },
                    set: { if !$0 { pendingBudgetDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingBudgetDeletion
            ) { budget in
                Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                    deleteBudget(budget)
                    pendingBudgetDeletion = nil
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { _ in
                Text(isEnglish
                    ? "The category budget will be deleted. You can undo."
                    : "ستُحذف ميزانية التصنيف. يمكنك التراجع.")
            }
            .alert(
                isEnglish ? "Cannot Delete Category" : "تعذّر حذف التصنيف",
                isPresented: Binding(
                    get: { categoryBlockMessage != nil },
                    set: { if !$0 { categoryBlockMessage = nil } }
                )
            ) {
                Button(isEnglish ? "OK" : "حسناً", role: .cancel) {}
            } message: {
                Text(categoryBlockMessage ?? "")
            }
            .sheet(item: $accountDeletionSheetAccount) { account in
                FinanceAccountDeletionSheet(account: account) { snapshot in
                    undoNotice = makeFinanceUndoNotice(
                        message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذف «\(snapshot.label)»",
                        snapshot: snapshot,
                        in: context
                    )
                }
                .appSheetPresentation()
            }
            .financeUndoBanner($undoNotice)
        }
    }

    // MARK: - 1. Income Pattern

    private var incomePatternSection: some View {
        Section {
            ForEach(IncomePattern.allCases) { pattern in
                let isSelected = selectedPattern == pattern
                Button {
                    withAnimation(.snappy) {
                        patternRaw = pattern.rawValue
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: pattern.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? Color.white : theme.colorIdentity.accent)
                            .frame(width: 34, height: 34)
                            .background(
                                isSelected ? theme.colorIdentity.accent : theme.colorIdentity.accent.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(pattern.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                            Text(pattern.subtitle)
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }

                        Spacer()

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(theme.colorIdentity.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text(isEnglish ? "Income Pattern" : "نمط الدخل")
        } footer: {
            Text(isEnglish
                ? "You can change this anytime. No fixed salary is assumed or required."
                : "يمكنك تغيير نمط الدخل في أي وقت. لا يُفرض عليك إدخال راتب ثابت أو متوقع.")
        }
    }

    // MARK: - 2. Currency Presets + Custom Field

    private var currencySection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(currencyPresets, id: \.self) { symbol in
                        let isSelected = currencyCode.trimmingCharacters(in: .whitespacesAndNewlines) == symbol
                        Button {
                            withAnimation(.snappy) {
                                currencyCode = symbol
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption2)
                                }
                                Text(symbol)
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                isSelected ? theme.colorIdentity.accent : AppColors.secondarySurface,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule()
                                    .strokeBorder(isSelected ? theme.colorIdentity.accent : AppColors.cardStroke, lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }

            TextField(
                isEnglish ? "Currency symbol or code (optional, e.g. SAR, YER, USD)" : "رمز العملة المخصص (مثل: ر.ي، ر.س، USD)",
                text: $currencyCode
            )
        } header: {
            Text(isEnglish ? "Currency Display" : "العملة")
        }
    }

    // MARK: - 3. Personal Accounts Management

    private var accountsSection: some View {
        Section {
            ForEach(accounts) { acc in
                let balance = FinanceStoreService.currentBalance(for: acc, transactions: transactions)
                HStack(spacing: 10) {
                    Image(systemName: acc.kind.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(acc.isArchived ? AppColors.secondaryText : theme.colorIdentity.accent)
                        .frame(width: 28, height: 28)
                        .background(theme.colorIdentity.accent.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(acc.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(acc.isArchived ? AppColors.secondaryText : Color.primary)
                        Text(acc.kind.title)
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer()

                    Text(FinanceAnalyticsEngine.formattedAmount(balance))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(balance >= 0 ? Color.primary : AppColors.crimson)

                    Button {
                        acc.isArchived.toggle()
                        try? context.save()
                    } label: {
                        Image(systemName: acc.isArchived ? "eye.slash" : "eye")
                            .font(.caption)
                            .foregroundStyle(acc.isArchived ? AppColors.secondaryText : theme.colorIdentity.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(acc.isArchived ? "إظهار الحساب" : "أرشفة الحساب")

                    Button(role: .destructive) {
                        pendingAccountDeletion = acc
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(AppColors.crimson)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEnglish ? "Delete account" : "حذف الحساب")
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TextField(isEnglish ? "New account name" : "اسم حساب جديد (مثل: محفظة، بنك)", text: $newAccountName)

                Picker(isEnglish ? "Account Kind" : "نوع الحساب", selection: $newAccountKind) {
                    ForEach(FinanceAccountKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                Button(isEnglish ? "Add Account" : "إضافة حساب") {
                    addAccount()
                }
                .disabled(newAccountName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.vertical, 2)
        } header: {
            Text(isEnglish ? "Personal Accounts" : "الحسابات الشخصية")
        } footer: {
            if unconfirmedExpenseOrTransferCount > 0 {
                Text(isEnglish
                    ? "\(unconfirmedExpenseOrTransferCount) expense/transfer transaction(s) are not confirmed and are excluded from actual balances."
                    : "يوجد \(unconfirmedExpenseOrTransferCount) معاملة مصروف/تحويل غير مؤكدة، ولا تُحتسب في الأرصدة الفعلية.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.luminousAmber)
            }
        }
    }

    // MARK: - 4. Budgets Management

    private var budgetsSection: some View {
        let expenseCats = categories.filter { $0.kind == .expense && !$0.isUncategorized }

        return Section {
            ForEach(budgets) { budget in
                let catName = categories.first(where: { $0.id == budget.categoryID })?.displayName ?? (isEnglish ? "Category" : "تصنيف")
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(catName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(budget.isEnabled ? Color.primary : AppColors.secondaryText)
                        Text(FinanceAnalyticsEngine.formattedAmount(budget.monthlyLimit))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(theme.colorIdentity.softTintText)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { budget.isEnabled },
                        set: { newValue in
                            budget.isEnabled = newValue
                            budget.updatedAt = .now
                            try? context.save()
                        }
                    ))
                    .labelsHidden()

                    Button(role: .destructive) {
                        pendingBudgetDeletion = budget
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(AppColors.crimson)
                    }
                    .buttonStyle(.plain)
                }
            }

            Picker(isEnglish ? "Category" : "التصنيف", selection: $budgetCategoryID) {
                Text(isEnglish ? "Choose category" : "اختر تصنيفاً").tag(UUID?.none)
                ForEach(expenseCats) { cat in
                    Text(cat.displayName).tag(UUID?.some(cat.id))
                }
            }

            TextField(isEnglish ? "Monthly limit" : "الحد الشهري الاختياري", text: $budgetLimitText)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif

            Button(isEnglish ? "Save Category Budget" : "حفظ ميزانية التصنيف") {
                saveBudget()
            }
            .disabled(budgetCategoryID == nil || Double(FinanceQuickEntryParser.convertArabicIndicDigits(budgetLimitText)) == nil)
        } header: {
            Text(isEnglish ? "Optional Category Budgets" : "ميزانيات التصنيفات (اختياري)")
        }
    }

    // MARK: - 5. Custom Categories

    private var customCategoriesSection: some View {
        Section {
            ForEach(customCategories) { cat in
                HStack(spacing: 10) {
                    Image(systemName: cat.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(cat.kind == .income ? AppColors.emerald : AppColors.electricIndigo)
                        .frame(width: 26, height: 26)
                        .background((cat.kind == .income ? AppColors.emerald : AppColors.electricIndigo).opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(cat.displayName)
                            .font(.subheadline.weight(.semibold))
                        Text(cat.kind == .income ? (isEnglish ? "Income" : "دخل") : (isEnglish ? "Expense" : "مصروف"))
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer()

                    Button(role: .destructive) {
                        requestCategoryDeletion(cat)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(AppColors.crimson)
                    }
                    .buttonStyle(.plain)
                }
            }

            Picker(isEnglish ? "Type" : "النوع", selection: $newCategoryKind) {
                Text(isEnglish ? "Expense" : "مصروف").tag(FinanceTransactionType.expense)
                Text(isEnglish ? "Income" : "دخل").tag(FinanceTransactionType.income)
            }
            .pickerStyle(.segmented)

            TextField(isEnglish ? "Custom category name" : "اسم التصنيف الجديد", text: $newCategoryName)
            TextField(isEnglish ? "Keywords (comma separated)" : "كلمات مفتاحية للتصنيف الذكي (اختياري)", text: $newCategoryKeywords)

            Button(isEnglish ? "Add Category" : "إضافة تصنيف مخصص") {
                addCustomCategory()
            }
            .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } header: {
            Text(isEnglish ? "Custom Categories" : "تصنيفات مخصصة")
        } footer: {
            if orphanTransactionCount > 0 {
                Text(isEnglish
                    ? "\(orphanTransactionCount) transaction(s) reference a category that no longer exists. They were left untouched."
                    : "يوجد \(orphanTransactionCount) معاملة تشير إلى تصنيف محذوف سابقاً. تُركت دون تغيير.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.luminousAmber)
            }
        }
    }

    // MARK: - Actions

    private var orphanTransactionCount: Int {
        FinanceDeletionService.orphanTransactionCount(transactions: transactions, categories: categories)
    }

    private var unconfirmedExpenseOrTransferCount: Int {
        FinanceDeletionService.unconfirmedExpenseOrTransferCount(transactions: transactions)
    }

    private func requestCategoryDeletion(_ category: FinanceCategory) {
        let plan = FinanceDeletionService.planCategoryDeletion(
            category,
            transactions: transactions,
            categories: categories,
            budgets: budgets,
            rules: rules
        )
        if let blocker = plan.blocker {
            categoryBlockMessage = blocker.message
        } else {
            pendingCategoryDeletion = category
        }
    }

    private func deleteCategory(_ category: FinanceCategory) {
        do {
            let snapshot = try FinanceDeletionService.deleteCategory(category, in: context)
            undoNotice = makeFinanceUndoNotice(
                message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذف «\(snapshot.label)»",
                snapshot: snapshot,
                in: context
            )
        } catch {
            categoryBlockMessage = error.localizedDescription
        }
    }

    private func deleteBudget(_ budget: FinanceBudget) {
        let snapshot = FinanceDeletionService.deleteBudget(budget, in: context)
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Budget deleted" : "حُذفت الميزانية",
            snapshot: snapshot,
            in: context
        )
    }

    private func deleteAccountDirectly(_ account: FinanceAccount) {
        // حساب برصيد افتتاحي غير صفري لا يُحذف مباشرة أبداً؛ تُفتح شاشة القرار.
        guard abs(account.initialBalance) < 0.0001 else {
            accountDeletionSheetAccount = account
            return
        }
        guard let snapshot = try? FinanceDeletionService.deleteAccount(
            account,
            destination: nil,
            initialBalanceHandling: .discard,
            in: context
        ) else { return }
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذف «\(snapshot.label)»",
            snapshot: snapshot,
            in: context
        )
    }

    private func addAccount() {
        let trimmed = newAccountName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let order = (accounts.map(\.sortOrder).max() ?? 0) + 1
        let acc = FinanceAccount(name: trimmed, kind: newAccountKind, sortOrder: order)
        context.insert(acc)
        try? context.save()
        newAccountName = ""
    }

    private func addCustomCategory() {
        let name = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let keywords = newCategoryKeywords
            .split(whereSeparator: { $0 == "," || $0 == "،" })
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let cat = FinanceCategory(
            key: "custom_\(UUID().uuidString.prefix(8))",
            nameAr: name,
            nameEn: name,
            kind: newCategoryKind,
            icon: newCategoryKind == .income ? "sparkles" : "tag.fill",
            colorName: newCategoryKind == .income ? "teal" : "indigo",
            keywords: keywords,
            isSystem: false,
            sortOrder: 50
        )
        context.insert(cat)
        try? context.save()
        newCategoryName = ""
        newCategoryKeywords = ""
    }

    private func saveBudget() {
        let converted = FinanceQuickEntryParser.convertArabicIndicDigits(budgetLimitText)
        guard let catID = budgetCategoryID, let limit = Double(converted), limit > 0 else { return }
        if let existing = budgets.first(where: { $0.categoryID == catID }) {
            existing.monthlyLimit = limit
            existing.isEnabled = true
            existing.updatedAt = .now
        } else {
            context.insert(FinanceBudget(categoryID: catID, monthlyLimit: limit))
        }
        try? context.save()
        budgetLimitText = ""
    }
}
