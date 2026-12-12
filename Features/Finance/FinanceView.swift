import SwiftUI
import SwiftData
import LocalAuthentication

/// القسم الرئيسي للمالية والدخل المتغير والتصنيف الذكي والملخص الشهري.
struct FinanceView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var dayStatuses: [FinanceDayStatus]
    @Query private var budgets: [FinanceBudget]
    @Query(sort: \FinanceObligation.dueDate) private var obligations: [FinanceObligation]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]
    @Query private var rules: [FinanceCategorizationRule]
    @Query private var recurringRules: [FinanceRecurringRule]
    @Query private var debts: [FinanceDebt]
    @Query private var savingsGoals: [FinanceSavingsGoal]

    @AppStorage(AppSettingsKeys.financeIncomePattern) private var patternRaw = IncomePattern.variableDaily.rawValue
    @AppStorage(AppSettingsKeys.financeHasCompletedSetup) private var hasCompletedSetup = false
    @AppStorage(AppSettingsKeys.financePrivacyLockEnabled) private var privacyLockEnabled = false
    @AppStorage(AppSettingsKeys.financeHideAmounts) private var hideAmounts = false
    @State private var isUnlocked = false
    @State private var authError: String? = nil

    @State private var showsSetup = false
    @State private var showsQuickEntry = false
    @State private var showsMonthlyReport = false
    @State private var showsTransactionsList = false
    @State private var showsRecurringRules = false
    @State private var showsDebts = false
    @State private var showsSavingsGoals = false
    @State private var editorTargetType: FinanceTransactionType?
    @State private var editingTransaction: FinanceTransaction?
    @State private var pendingTransactionDeletion: FinanceTransaction?
    @State private var editingObligation: FinanceObligation?
    @State private var pendingObligationDeletion: FinanceObligation?
    @State private var showsObligationCreator = false
    @State private var paymentTarget: FinanceObligation?
    @State private var showsPaidObligations = false
    @State private var undoNotice: FinanceUndoNotice?
    @State private var showsWalletAdder = false
    @State private var newWalletName = ""
    @State private var newWalletBalance = ""
    @State private var quickInputText = ""
    @State private var quickOverrideType: FinanceTransactionType?
    @State private var quickOverrideCategoryID: UUID?
    @State private var quickAccountID: UUID?
    @State private var quickTargetAccountID: UUID?
    @State private var quickSavedMessage: String?
    @FocusState private var isQuickInputFocused: Bool

    private var isEnglish: Bool { AppLanguage.current() == .english }
    private var pattern: IncomePattern { IncomePattern(rawValue: patternRaw) ?? .variableDaily }
    private var currentMonth: FinanceMonthKey { FinanceMonthKey.from(date: .now) }
    private var todayKey: String { DayKey.today(calendar: .gregorian()).rawValue }

    private var savingsIDs: Set<UUID> {
        Set(accounts.filter { $0.kind == .savings }.map(\.id))
    }

    private var summary: MonthlyFinancialSummary {
        FinanceAnalyticsEngine.summarizeMonth(
            currentMonth,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            budgets: budgets.map(\.snapshot),
            obligations: obligations.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )
    }

    private var insights: [FinanceInsightItem] {
        FinanceAnalyticsEngine.generateInsights(
            summary: summary,
            transactions: transactions.map(\.snapshot),
            incomePattern: pattern,
            isEnglish: isEnglish
        )
    }

    var body: some View {
        Group {
            if privacyLockEnabled && !isUnlocked {
                privacyLockScreen
            } else {
                ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                primaryActionsHeader
                #if os(macOS)
                HStack(alignment: .top, spacing: AppSpacing.lg) {
                    monthlyHeroCard
                        .frame(maxWidth: .infinity)
                    macOSCashflowChartCard
                        .frame(maxWidth: .infinity)
                }

                if pattern.emphasizesDailyTracking {
                    variableDailyTrackerCard
                }

                if !insights.isEmpty {
                    insightsCard
                }

                HStack(alignment: .top, spacing: AppSpacing.lg) {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        monthlyCategoriesPreviewCard
                        obligationsCard
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        accountsCard
                        toolsQuickAccessCard
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        recentTransactionsCard
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                #else
                monthlyHeroCard

                if pattern.emphasizesDailyTracking {
                    variableDailyTrackerCard
                }

                if !insights.isEmpty {
                    insightsCard
                }

                monthlyCategoriesPreviewCard
                accountsCard
                toolsQuickAccessCard
                obligationsCard
                recentTransactionsCard
                #endif
            }
            .appScreenContent(maxWidth: .infinity)
        }
            }
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.finance.title, displayMode: .large)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    withAnimation(.snappy) { hideAmounts.toggle() }
                } label: {
                    Label(hideAmounts ? (isEnglish ? "Show Amounts" : "إظهار المبالغ") : (isEnglish ? "Hide Amounts" : "إخفاء المبالغ"), systemImage: hideAmounts ? "eye.slash" : "eye")
                }
                .help(hideAmounts ? (isEnglish ? "Show Amounts" : "إظهار المبالغ") : (isEnglish ? "Hide Amounts" : "إخفاء المبالغ"))
                Button(isEnglish ? "Monthly Report" : "التقرير الشهري", systemImage: "chart.bar.doc.horizontal") {
                    showsMonthlyReport = true
                }
                .help(isEnglish ? "Open Monthly Report" : "فتح التقرير الشهري")
                Button(isEnglish ? "Setup" : "إعداد الملف المالي", systemImage: "slider.horizontal.3") {
                    showsSetup = true
                }
                .help(isEnglish ? "Finance Setup" : "إعداد الملف المالي")
            }
        }
        .onAppear {
            FinanceStoreService.ensureDefaultsSeeded(in: context)
            if privacyLockEnabled && !isUnlocked {
                authenticateFinance()
            }
        }
        .sheet(isPresented: $showsSetup) {
            FinanceSetupSheet()
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsQuickEntry) {
            FinanceQuickEntryView(initialText: quickInputText)
                .appSheetPresentation()
        }
        .onChange(of: quickInputText) { _, newVal in
            if newVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                quickOverrideType = nil
                quickOverrideCategoryID = nil
            }
        }
        .sheet(isPresented: $showsMonthlyReport) {
            FinanceMonthlyReportView()
                .appSheetPresentation()
        }
        .sheet(item: Binding(
            get: { editorTargetType.map { SheetTypeWrapper(type: $0) } },
            set: { if $0 == nil { editorTargetType = nil } }
        )) { wrapper in
            FinanceTransactionEditorView(initialType: wrapper.type) { snapshot in
                showTransactionUndo(snapshot)
            }
                .appSheetPresentation()
        }
        .sheet(item: $editingTransaction) { tx in
            FinanceTransactionEditorView(initialType: tx.type, editingTransaction: tx) { snapshot in
                showTransactionUndo(snapshot)
            }
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsTransactionsList) {
            FinanceTransactionsListView()
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsRecurringRules) {
            FinanceRecurringRulesView(hideAmounts: hideAmounts)
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsDebts) {
            FinanceDebtsView(hideAmounts: hideAmounts)
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsSavingsGoals) {
            FinanceSavingsGoalsView(hideAmounts: hideAmounts)
                .appSheetPresentation()
        }
        .sheet(item: $editingObligation) { obligation in
            FinanceObligationEditorView(obligation: obligation)
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsObligationCreator) {
            FinanceObligationEditorView(obligation: nil)
                .appSheetPresentation()
        }
        .sheet(item: $paymentTarget) { obligation in
            FinanceObligationPaymentSheet(obligation: obligation) { snapshot in
                showObligationPaymentUndo(snapshot)
            }
            .appSheetPresentation()
        }
        .confirmationDialog(
            isEnglish ? "Delete Transaction?" : "حذف المعاملة؟",
            isPresented: Binding(
                get: { pendingTransactionDeletion != nil },
                set: { if !$0 { pendingTransactionDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingTransactionDeletion
        ) { tx in
            Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                deleteTransaction(tx)
            }
            Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
        } message: { tx in
            Text(isEnglish
                ? "“\(tx.title)” (\(FinanceAnalyticsEngine.formattedAmount(tx.amount))) will be deleted. You can undo."
                : "ستُحذف «\(tx.title)» (\(FinanceAnalyticsEngine.formattedAmount(tx.amount))). يمكنك التراجع.")
        }
        .confirmationDialog(
            isEnglish ? "Delete Obligation?" : "حذف الالتزام؟",
            isPresented: Binding(
                get: { pendingObligationDeletion != nil },
                set: { if !$0 { pendingObligationDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingObligationDeletion
        ) { obligation in
            Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                deleteObligation(obligation)
            }
            Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
        } message: { obligation in
            Text(obligationDeleteMessage(obligation))
        }
        .financeUndoBanner($undoNotice)
    }

    private struct SheetTypeWrapper: Identifiable {
        let type: FinanceTransactionType
        var id: String { type.rawValue }
    }

    private var savingsBalanceRatio: Double {
        guard summary.confirmedIncome > 0 else { return 0 }
        return min(max(summary.netCashFlow / summary.confirmedIncome, 0), 1)
    }

    // MARK: - 1. Primary Actions (Upgraded Glassmorphic Capsule Pills + Smart Quick Entry)

    private var primaryActionsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    editorTargetType = .income
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 24, height: 24)
                            .background(AppColors.emerald, in: Circle())
                            .shadow(color: AppColors.emerald.opacity(0.55), radius: 5)

                        Text(isEnglish ? "Add Income" : "إضافة دخل")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.primary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background {
                        ZStack {
                            Capsule()
                                .fill(AppColors.emerald.opacity(colorScheme == .dark ? 0.22 : 0.14))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(colorScheme == .dark ? 0.16 : 0.35), Color.clear],
                                        startPoint: .top,
                                        endPoint: .center
                                    )
                                )
                        }
                    }
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [AppColors.emerald.opacity(0.85), AppColors.brightTeal.opacity(0.45)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.1
                            )
                    }
                    .shadow(color: AppColors.emerald.opacity(0.24), radius: 10, y: 3)
                }
                .buttonStyle(.plain)

                Button {
                    editorTargetType = .expense
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "minus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 24, height: 24)
                            .background(AppColors.crimson, in: Circle())
                            .shadow(color: AppColors.crimson.opacity(0.55), radius: 5)

                        Text(isEnglish ? "Add Expense" : "إضافة مصروف")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.primary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background {
                        ZStack {
                            Capsule()
                                .fill(AppColors.crimson.opacity(colorScheme == .dark ? 0.20 : 0.12))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(colorScheme == .dark ? 0.14 : 0.30), Color.clear],
                                        startPoint: .top,
                                        endPoint: .center
                                    )
                                )
                        }
                    }
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [AppColors.crimson.opacity(0.85), AppColors.emberCoral.opacity(0.45)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.1
                            )
                    }
                    .shadow(color: AppColors.crimson.opacity(0.22), radius: 10, y: 3)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(theme.colorIdentity.softTintText)

                    TextField(
                        isEnglish ? "Smart Quick Entry (e.g., Petrol 5000)" : "إدخال ذكي سريع (مثال: بنزين 5000)...",
                        text: $quickInputText
                    )
                    .font(.subheadline)
                    .focused($isQuickInputFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        if inlineQuickCanSave {
                            saveInlineQuickEntry()
                        } else {
                            showsQuickEntry = true
                        }
                    }

                    if !quickInputText.isEmpty {
                        Button {
                            withAnimation(.snappy) {
                                quickInputText = ""
                                quickOverrideType = nil
                                quickOverrideCategoryID = nil
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            showsQuickEntry = true
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isEnglish ? "Open full quick entry" : "فتح الإدخال الكامل")
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(
                    colorScheme == .dark ? Color.white.opacity(0.06) : AppColors.cardBackground,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .strokeBorder(
                            isQuickInputFocused ? theme.colorIdentity.accent.opacity(0.65) : AppColors.cardStroke,
                            lineWidth: isQuickInputFocused ? 1.3 : 1
                        )
                }

                Button {
                    editorTargetType = .transfer
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.colorIdentity.softTintText)
                        .frame(width: 44, height: 44)
                        .background(
                            colorScheme == .dark ? Color.white.opacity(0.07) : AppColors.cardBackground,
                            in: Circle()
                        )
                        .overlay {
                            Circle()
                                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Transfer between accounts" : "تحويل بين الحسابات")
                .help(isEnglish ? "Transfer between accounts" : "تحويل بين الحسابات")

                #if os(macOS)
                Label(pattern.title, systemImage: pattern.systemImage)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.financeSage)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(AppColors.financeSage.opacity(0.12), in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(AppColors.financeSage.opacity(0.28), lineWidth: 1)
                    }
                #endif
            }

            if let parsed = inlineParsedTransaction {
                inlineQuickPreviewCard(parsed)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if let savedMsg = quickSavedMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppColors.emerald)
                    Text(savedMsg)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.emerald)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(AppColors.emerald.opacity(0.12), in: Capsule())
                .transition(.opacity)
            }

            if !hasCompletedSetup {
                Button {
                    showsSetup = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: pattern.systemImage)
                            .foregroundStyle(theme.colorIdentity.softTintText)
                        Text(isEnglish ? "Pattern: \(pattern.title) — Tap to customize" : "نمط الدخل الحالي: \(pattern.title) — اضغط للتخصيص")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.colorIdentity.softTintText)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.caption2)
                            .foregroundStyle(theme.colorIdentity.softTintText)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(theme.colorIdentity.accent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 1B. Live Quick-Entry Preview & Direct Save

    private var inlineParsedTransaction: ParsedQuickTransaction? {
        let trimmed = quickInputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return FinanceQuickEntryParser.parse(
            trimmed,
            categories: categories.map(\.snapshot),
            learnedRules: rules.map(\.snapshot),
            pastTransactions: transactions.prefix(80).map(\.snapshot)
        )
    }

    private var inlineEffectiveType: FinanceTransactionType {
        quickOverrideType ?? inlineParsedTransaction?.type ?? .expense
    }

    private var inlineEffectiveCategoryID: UUID? {
        if let quickOverrideCategoryID { return quickOverrideCategoryID }
        guard inlineEffectiveType != .transfer else { return nil }
        if let parsed = inlineParsedTransaction, parsed.type == inlineEffectiveType {
            return parsed.categorySuggestion.categoryID
        }
        let title = inlineParsedTransaction?.cleanTitle ?? quickInputText
        return FinanceCategorizationEngine.suggestCategory(
            description: title,
            type: inlineEffectiveType,
            categories: categories.map(\.snapshot),
            learnedRules: rules.map(\.snapshot),
            pastTransactions: transactions.prefix(80).map(\.snapshot)
        ).categoryID
    }

    private var inlineActiveAccounts: [FinanceAccount] {
        accounts.filter { !$0.isArchived }
    }

    private var inlineSelectedAccount: FinanceAccount? {
        if let id = quickAccountID, let acc = inlineActiveAccounts.first(where: { $0.id == id }) {
            return acc
        }
        return inlineActiveAccounts.first
    }

    private var inlineTargetAccount: FinanceAccount? {
        if let id = quickTargetAccountID, let acc = inlineActiveAccounts.first(where: { $0.id == id && $0.id != inlineSelectedAccount?.id }) {
            return acc
        }
        return inlineActiveAccounts.first(where: { $0.id != inlineSelectedAccount?.id })
    }

    private var inlineQuickCanSave: Bool {
        guard let parsed = inlineParsedTransaction, let amt = parsed.amount, amt > 0 else { return false }
        if inlineEffectiveType == .transfer {
            return inlineSelectedAccount != nil && inlineTargetAccount != nil
        }
        return !parsed.cleanTitle.isEmpty || !parsed.rawText.isEmpty
    }

    private func inlineQuickPreviewCard(_ parsed: ParsedQuickTransaction) -> some View {
        let type = inlineEffectiveType
        let tint: Color = switch type {
        case .income: AppColors.emerald
        case .expense: AppColors.crimson
        case .transfer: AppColors.electricIndigo
        }
        let matchingCategories = categories.filter { $0.kind == type }
        let selectedCat = inlineEffectiveCategoryID.flatMap { id in categories.first(where: { $0.id == id }) }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(FinanceTransactionType.allCases) { t in
                        Button(t.title, systemImage: t.systemImage) {
                            quickOverrideType = t
                            quickOverrideCategoryID = nil
                        }
                    }
                } label: {
                    Label(type.title, systemImage: type.systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(tint.opacity(0.16), in: Capsule())
                }

                Text(parsed.cleanTitle.isEmpty ? parsed.rawText : parsed.cleanTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)

                Spacer()

                if let amt = parsed.amount, amt > 0 {
                    Text(FinanceAnalyticsEngine.formattedAmount(amt))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(tint)
                } else {
                    Label(isEnglish ? "Add amount" : "أدخل المبلغ", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                }
            }

            HStack(spacing: 8) {
                if type != .transfer {
                    Menu {
                        ForEach(matchingCategories) { cat in
                            Button(cat.displayName, systemImage: cat.icon) {
                                quickOverrideCategoryID = cat.id
                            }
                        }
                    } label: {
                        Label(selectedCat?.displayName ?? (isEnglish ? "Uncategorized" : "غير مصنّف"), systemImage: selectedCat?.icon ?? "tag.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.colorIdentity.softTintText)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                    }
                }

                Menu {
                    ForEach(inlineActiveAccounts) { acc in
                        Button(acc.name, systemImage: acc.kind.systemImage) {
                            quickAccountID = acc.id
                        }
                    }
                } label: {
                    Label(inlineSelectedAccount?.name ?? (isEnglish ? "Account" : "الحساب"), systemImage: inlineSelectedAccount?.kind.systemImage ?? "wallet.bifold")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: Capsule())
                }

                if type == .transfer, let target = inlineTargetAccount {
                    Menu {
                        ForEach(inlineActiveAccounts.filter { $0.id != inlineSelectedAccount?.id }) { acc in
                            Button(acc.name, systemImage: acc.kind.systemImage) {
                                quickTargetAccountID = acc.id
                            }
                        }
                    } label: {
                        Label("→ \(target.name)", systemImage: target.kind.systemImage)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.electricIndigo)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(AppColors.electricIndigo.opacity(0.14), in: Capsule())
                    }
                }

                Spacer()

                Button {
                    showsQuickEntry = true
                } label: {
                    Text(isEnglish ? "Edit" : "تعديل")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                }
                .buttonStyle(.plain)

                Button {
                    saveInlineQuickEntry()
                } label: {
                    Label(isEnglish ? "Save" : "حفظ", systemImage: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(inlineQuickCanSave ? tint : AppColors.secondaryText.opacity(0.4), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!inlineQuickCanSave)
            }
        }
        .padding(12)
        .background(financeGlassBackground(glowTint: tint))
    }

    private func saveInlineQuickEntry() {
        guard let parsed = inlineParsedTransaction, let amt = parsed.amount, amt > 0 else { return }
        let type = inlineEffectiveType
        let cleanTitle = parsed.cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? type.title : cleanTitle
        let catID = type == .transfer ? nil : inlineEffectiveCategoryID
        let tx = FinanceTransaction(
            type: type,
            status: .confirmed,
            amount: amt,
            date: .now,
            title: finalTitle,
            categoryID: catID,
            accountID: inlineSelectedAccount?.id,
            targetAccountID: type == .transfer ? inlineTargetAccount?.id : nil,
            workType: type == .income ? parsed.suggestedWorkType : "",
            wasAutoCategorized: quickOverrideCategoryID == nil
        )
        context.insert(tx)
        if let catID, type != .transfer,
           let cat = categories.first(where: { $0.id == catID }),
           !cat.isUncategorized {
            FinanceStoreService.learnCategoryCorrection(
                description: finalTitle,
                chosenCategoryID: catID,
                type: type,
                in: context
            )
        }
        try? context.save()
        isQuickInputFocused = false
        withAnimation(.snappy) {
            quickInputText = ""
            quickOverrideType = nil
            quickOverrideCategoryID = nil
            quickSavedMessage = isEnglish
                ? "Saved: \(finalTitle) (\(FinanceAnalyticsEngine.formattedAmount(amt)))"
                : "تم الحفظ: \(finalTitle) (\(FinanceAnalyticsEngine.formattedAmount(amt)))"
        }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.easeOut) {
                quickSavedMessage = nil
            }
        }
    }

    // MARK: - 2. Space-Optimized Monthly Hero Card

    private var monthlyHeroCard: some View {
        let balancePct = Int((savingsBalanceRatio * 100).rounded())
        let isSurplus = summary.netCashFlow >= 0
        let heroTint = isSurplus ? AppColors.emerald : AppColors.crimson

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentMonth.displayTitle())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                    Text(isEnglish ? "Net Cash Flow" : "صافي التدفق الشهري")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.primary)
                }
                Spacer()
                Button {
                    showsMonthlyReport = true
                } label: {
                    Label(isEnglish ? "Full Report" : "التقرير الكامل", systemImage: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.colorIdentity.softTintText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(theme.colorIdentity.accent.opacity(0.35), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .center, spacing: 14) {
                Text(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.netCashFlow, hidden: hideAmounts))
                    .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(heroTint)
                    .shadow(color: heroTint.opacity(0.35), radius: 8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(heroTint)
                            .frame(width: 7, height: 7)
                            .shadow(color: heroTint.opacity(0.7), radius: 4)
                        Text(isEnglish ? "Balance \(balancePct)%" : "نسبة التوازن \(balancePct)٪")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.primary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [AppColors.emerald, theme.colorIdentity.accent, AppColors.brightTeal],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(geo.size.width * savingsBalanceRatio, savingsBalanceRatio > 0 ? 8 : 0))
                                .shadow(color: heroTint.opacity(0.4), radius: 4)
                        }
                    }
                    .frame(width: 126, height: 7)
                }
            }

            HStack(spacing: 10) {
                summaryPill(
                    title: isEnglish ? "Confirmed Income" : "دخل مؤكد",
                    amount: summary.confirmedIncome,
                    tint: AppColors.emerald
                )
                summaryPill(
                    title: isEnglish ? "Expenses" : "مصروفات",
                    amount: summary.totalExpenses,
                    tint: AppColors.crimson
                )
                if summary.expectedIncome + summary.estimatedIncome > 0 {
                    summaryPill(
                        title: isEnglish ? "Expected" : "متوقع",
                        amount: summary.expectedIncome + summary.estimatedIncome,
                        tint: AppColors.luminousAmber
                    )
                }
                if summary.expectedExpenses > 0 {
                    summaryPill(
                        title: isEnglish ? "Expected Expenses" : "مصروفات متوقعة",
                        amount: summary.expectedExpenses,
                        tint: AppColors.luminousAmber
                    )
                }
            }

            let monthTxCount = transactions.filter { currentMonth.contains($0.date) && $0.type != .transfer }.count
            HStack(spacing: 8) {
                Image(systemName: isSurplus ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(heroTint)
                Text(isSurplus
                    ? (isEnglish ? "Available Surplus: \(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.netCashFlow, hidden: hideAmounts))" : "فائض متاح: \(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.netCashFlow, hidden: hideAmounts))")
                    : (isEnglish ? "Monthly Deficit: \(FinanceAnalyticsEngine.formattedAmountOrMasked(abs(summary.netCashFlow), hidden: hideAmounts))" : "عجز الشهر: \(FinanceAnalyticsEngine.formattedAmountOrMasked(abs(summary.netCashFlow), hidden: hideAmounts))"))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(heroTint)
                Spacer()
                Text(isEnglish ? "\(monthTxCount) tx" : "\(monthTxCount) معاملة")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AppColors.secondaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(heroTint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .background(financeGlassBackground(glowTint: heroTint))
    }

    private func financeGlassBackground(glowTint: Color) -> some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(colorScheme == .dark ? Color.white.opacity(0.05) : AppColors.cardBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [glowTint.opacity(0.55), AppColors.cardStroke, glowTint.opacity(0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .shadow(color: glowTint.opacity(colorScheme == .dark ? 0.16 : 0.06), radius: 12, y: 4)
    }

    private func summaryPill(title: String, amount: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
            Text(FinanceAnalyticsEngine.formattedAmountOrMasked(amount, hidden: hideAmounts))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(colorScheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 1)
        }
    }

    #if os(macOS)
    private var macOSCashflowChartCard: some View {
        let cal = Calendar.gregorian()
        let todayStart = cal.startOfDay(for: .now)
        let offsets: [Int] = [6, 5, 4, 3, 2, 1, 0]
        let last7: [(label: String, income: Double, expense: Double)] = offsets.map { offset in
            let day = cal.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
            let dayTxs = transactions.filter { cal.isDate($0.date, inSameDayAs: day) && $0.type != .transfer }
            let inc = dayTxs.filter { $0.type == .income && $0.status == .confirmed }.reduce(0) { $0 + $1.amount }
            let exp = dayTxs.filter { $0.type == .expense && $0.status == .confirmed }.reduce(0) { $0 + $1.amount }
            let wd = cal.component(.weekday, from: day)
            return (String(Weekday.shortName(wd).prefix(2)), inc, exp)
        }
        let maxFlow = max(1, last7.map { max($0.income, $0.expense) }.max() ?? 1)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "7-Day Cashflow" : "التدفق النقدي (آخر 7 أيام)",
                    systemImage: "chart.bar.fill",
                    tint: AppColors.brightTeal
                )
                Spacer()
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        Circle().fill(AppColors.emerald).frame(width: 7, height: 7)
                        Text(isEnglish ? "Income" : "دخل").font(.caption2).foregroundStyle(AppColors.secondaryText)
                    }
                    HStack(spacing: 4) {
                        Circle().fill(AppColors.emberCoral).frame(width: 7, height: 7)
                        Text(isEnglish ? "Expense" : "مصروف").font(.caption2).foregroundStyle(AppColors.secondaryText)
                    }
                }
            }

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(last7.enumerated()), id: \.offset) { _, pt in
                    VStack(spacing: 5) {
                        HStack(alignment: .bottom, spacing: 3) {
                            Capsule()
                                .fill(
                                    pt.income > 0
                                        ? LinearGradient(colors: [AppColors.emerald, AppColors.brightTeal], startPoint: .bottom, endPoint: .top)
                                        : LinearGradient(colors: [AppColors.secondarySurface, AppColors.secondarySurface], startPoint: .bottom, endPoint: .top)
                                )
                                .frame(width: 8, height: pt.income > 0 ? max(10, 88 * (pt.income / maxFlow)) : 6)

                            Capsule()
                                .fill(
                                    pt.expense > 0
                                        ? LinearGradient(colors: [AppColors.crimson, AppColors.emberCoral], startPoint: .bottom, endPoint: .top)
                                        : LinearGradient(colors: [AppColors.secondarySurface, AppColors.secondarySurface], startPoint: .bottom, endPoint: .top)
                                )
                                .frame(width: 8, height: pt.expense > 0 ? max(10, 88 * (pt.expense / maxFlow)) : 6)
                        }
                        .frame(height: 92, alignment: .bottom)

                        Text(pt.label)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            if let topCat = summary.expensesByCategory.first {
                HStack(spacing: 8) {
                    Image(systemName: topCat.icon)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.electricIndigo)
                    Text(isEnglish ? "Top Expense: \(topCat.categoryName)" : "أعلى فئة إنفاق: \(topCat.categoryName)")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text("\(FinanceAnalyticsEngine.formattedAmountOrMasked(topCat.totalAmount, hidden: hideAmounts)) (\(Int(topCat.sharePercent.rounded()))٪)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.electricIndigo)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(AppColors.electricIndigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(financeGlassBackground(glowTint: AppColors.brightTeal))
    }
    #endif

    // MARK: - 3. Variable Daily Income Quick Tracker

    private var variableDailyTrackerCard: some View {
        let todayIncome = transactions
            .filter { $0.type == .income && $0.status == .confirmed && $0.dayKey == todayKey }
            .reduce(0) { $0 + $1.amount }
        let todayStatus = dayStatuses.first(where: { $0.dayKey == todayKey })?.status

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Today's Variable Earnings" : "متابعة الدخل اليومي المتغير",
                    systemImage: "waveform.path.ecg",
                    tint: AppColors.financeSage
                )
                Spacer()
                Text(pattern.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.financeSage)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(todayIncome > 0
                        ? FinanceAnalyticsEngine.formattedAmountOrMasked(todayIncome, hidden: hideAmounts)
                        : (todayStatus?.title ?? (isEnglish ? "Not recorded yet" : "لم يُسجّل اليوم بعد")))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(todayIncome > 0 ? AppColors.emerald : .primary)

                    Text(isEnglish
                        ? "This week: \(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.weeklyConfirmedIncome, hidden: hideAmounts)) · Avg earning day: \(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.averageOnEarningDays, hidden: hideAmounts))"
                        : "هذا الأسبوع: \(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.weeklyConfirmedIncome, hidden: hideAmounts)) · متوسط يوم العمل: \(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.averageOnEarningDays, hidden: hideAmounts))")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                Button {
                    editorTargetType = .income
                } label: {
                    Label(isEnglish ? "Log Earnings" : "تسجيل دخل اليوم", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppColors.financeSage, in: Capsule())
                }
                .buttonStyle(.plain)

                if todayIncome == 0 {
                    Button {
                        FinanceStoreService.markVariableDayStatus(dayKey: todayKey, status: .noWork, in: context)
                    } label: {
                        Text(isEnglish ? "No Work" : "بدون عمل")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(todayStatus == .noWork ? .white : AppColors.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(todayStatus == .noWork ? AppColors.electricIndigo : AppColors.secondarySurface, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        FinanceStoreService.markVariableDayStatus(dayKey: todayKey, status: .noIncome, in: context)
                    } label: {
                        Text(isEnglish ? "No Income" : "بلا دخل")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(todayStatus == .noIncome ? .white : AppColors.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(todayStatus == .noIncome ? AppColors.luminousAmber : AppColors.secondarySurface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .appCard()
    }

    // MARK: - 4. Smart Financial Insights

    private var insightsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: isEnglish ? "Financial Observations" : "ملاحظات مالية ذكية",
                systemImage: "lightbulb.fill",
                tint: AppColors.financeGold
            )

            ForEach(insights) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(item.isWarning ? AppColors.luminousAmber : AppColors.financeSage)
                        .frame(width: 28, height: 28)
                        .background((item.isWarning ? AppColors.luminousAmber : AppColors.financeSage).opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                        Text(item.detail)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
        }
        .appCard()
    }

    // MARK: - 5. Monthly Expense Categories Preview

    private var monthlyCategoriesPreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Monthly Spending" : "تصنيف مصروفات الشهر",
                    systemImage: "chart.pie.fill",
                    tint: AppColors.electricIndigo
                )
                Spacer()
                Button(isEnglish ? "Details" : "التفاصيل") {
                    showsMonthlyReport = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.electricIndigo)
                .buttonStyle(.borderless)
            }

            if summary.expensesByCategory.isEmpty {
                Text(isEnglish ? "No expenses recorded this month yet." : "لا مصروفات مسجلة لهذا الشهر بعد.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(summary.expensesByCategory.prefix(5)) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Label(item.categoryName, systemImage: item.icon)
                                .font(.subheadline)
                                .lineLimit(1)
                            Spacer()
                            Text("\(FinanceAnalyticsEngine.formattedAmountOrMasked(item.totalAmount, hidden: hideAmounts)) (\(Int(item.sharePercent.rounded()))٪)")
                                .font(.caption.weight(.semibold).monospacedDigit())
                        }
                        ProgressBar(fraction: min(1.0, item.sharePercent / 100.0), tint: AppColors.electricIndigo, height: 5)
                    }
                }
            }
        }
        .appCard()
    }

    // MARK: - 6. Wallets & Personal Accounts

    private var accountsCard: some View {
        let active = accounts.filter { !$0.isArchived }
        let wallets = active.filter { $0.kind == .wallet }
        let otherAccounts = active.filter { $0.kind != .wallet }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Wallets & Accounts" : "المحافظ والحسابات",
                    systemImage: "wallet.bifold.fill",
                    tint: AppColors.brightTeal,
                    count: active.count
                )
                Spacer()
                Button {
                    withAnimation(.snappy) { showsWalletAdder.toggle() }
                } label: {
                    Label(isEnglish ? "Wallet" : "+ محفظة", systemImage: showsWalletAdder ? "xmark" : "plus")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme.colorIdentity.softTintText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)

                Button(isEnglish ? "Transfer" : "تحويل") {
                    editorTargetType = .transfer
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.electricIndigo)
                .buttonStyle(.borderless)
            }

            if showsWalletAdder {
                HStack(spacing: 8) {
                    TextField(isEnglish ? "Wallet name" : "اسم المحفظة (مثلاً: العمل)", text: $newWalletName)
                        .textFieldStyle(.roundedBorder)
                    TextField(isEnglish ? "Balance" : "الرصيد", text: $newWalletBalance)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 82)
                    Button(isEnglish ? "Add" : "إضافة") {
                        addQuickWallet()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.emerald)
                }
            }

            if !wallets.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isEnglish ? "Wallets" : "المحافظ")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme.colorIdentity.softTintText)
                    ForEach(wallets) { wallet in
                        accountBalanceRow(wallet, accent: theme.colorIdentity.accent)
                    }
                }
            }

            if !otherAccounts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if !wallets.isEmpty {
                        Text(isEnglish ? "Accounts" : "الحسابات")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    ForEach(otherAccounts) { acc in
                        accountBalanceRow(acc, accent: AppColors.brightTeal)
                    }
                }
            }
        }
        .appCard()
    }

    private var toolsQuickAccessCard: some View {
        let activeRecurring = recurringRules.filter(\.isEnabled).count
        let activeDebts = debts.filter { !$0.isSettled }.count
        let activeGoals = savingsGoals.filter { !$0.isCompleted }.count

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: isEnglish ? "Financial Tools" : "أدوات مالية إضافية",
                systemImage: "square.grid.2x2.fill",
                tint: theme.colorIdentity.accent
            )

            HStack(spacing: 8) {
                financeToolButton(
                    title: isEnglish ? "Recurring" : "المتكررة",
                    count: activeRecurring,
                    systemImage: "repeat.circle.fill",
                    tint: AppColors.electricIndigo
                ) { showsRecurringRules = true }

                financeToolButton(
                    title: isEnglish ? "Debts" : "الديون",
                    count: activeDebts,
                    systemImage: "person.2.crop.square.stack.fill",
                    tint: AppColors.luminousAmber
                ) { showsDebts = true }

                financeToolButton(
                    title: isEnglish ? "Savings" : "الادخار",
                    count: activeGoals,
                    systemImage: "target",
                    tint: AppColors.emerald
                ) { showsSavingsGoals = true }
            }
        }
        .appCard()
    }

    private func financeToolButton(
        title: String,
        count: Int,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                    if count > 0 {
                        Text("\(count)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(tint)
                    }
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(tint.opacity(colorScheme == .dark ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tint.opacity(0.22), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func accountBalanceRow(_ acc: FinanceAccount, accent: Color) -> some View {
        let balance = FinanceStoreService.currentBalance(for: acc, transactions: transactions)
        return HStack(spacing: 8) {
            Image(systemName: acc.kind.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 26, height: 26)
                .background(accent.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(acc.name)
                    .font(.subheadline.weight(.medium))
                Text(acc.kind.title)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            Spacer()
            Text(FinanceAnalyticsEngine.formattedAmountOrMasked(balance, hidden: hideAmounts))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(balance >= 0 ? Color.primary : AppColors.crimson)
        }
        .padding(.vertical, 2)
    }

    private func addQuickWallet() {
        let clean = newWalletName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let initial = Double(FinanceQuickEntryParser.convertArabicIndicDigits(newWalletBalance)) ?? 0
        context.insert(FinanceAccount(name: clean, kind: .wallet, initialBalance: max(0, initial), sortOrder: accounts.count))
        try? context.save()
        newWalletName = ""
        newWalletBalance = ""
        showsWalletAdder = false
    }

    // MARK: - 7. Upcoming Obligations

    private var obligationsCard: some View {
        let pending = obligations.filter { !$0.isPaid }
        let groups = FinanceObligationGrouping.groups(obligations)
        let overdue = FinanceObligationGrouping.overdueCount(obligations)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SectionHeader(
                    title: isEnglish ? "Obligations" : "الالتزامات",
                    systemImage: "calendar.badge.exclamationmark",
                    tint: AppColors.luminousAmber,
                    count: pending.isEmpty ? nil : pending.count
                )

                if overdue > 0 {
                    Text(isEnglish ? "Overdue \(overdue)" : "متأخر \(overdue)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.crimson)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(AppColors.crimson.opacity(0.13), in: Capsule())
                }

                Spacer()
                Button {
                    showsObligationCreator = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(AppColors.luminousAmber)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Add obligation" : "إضافة التزام")
            }

            if obligations.isEmpty {
                Text(isEnglish ? "No obligations yet." : "لا توجد التزامات مالية بعد.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(groups) { group in
                    if group.kind == .paid {
                        DisclosureGroup(isExpanded: $showsPaidObligations) {
                            ForEach(group.obligations) { obligation in
                                obligationRow(obligation)
                            }
                        } label: {
                            obligationGroupHeader(group)
                        }
                    } else {
                        obligationGroupHeader(group)
                        ForEach(group.obligations) { obligation in
                            obligationRow(obligation)
                        }
                    }
                }
            }
        }
        .appCard()
    }

    private func obligationGroupHeader(_ group: FinanceObligationGroup) -> some View {
        HStack(spacing: 6) {
            Label(group.kind.title, systemImage: group.kind.systemImage)
                .font(.caption.weight(.bold))
                .foregroundStyle(obligationGroupTint(group.kind))
            Spacer()
            Text("\(group.obligations.count)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)
        }
        .padding(.top, 2)
    }

    private func obligationGroupTint(_ kind: FinanceObligationGroupKind) -> Color {
        switch kind {
        case .overdue: return AppColors.crimson
        case .soon:    return AppColors.luminousAmber
        case .later:   return AppColors.electricIndigo
        case .paid:    return AppColors.emerald
        }
    }

    private func obligationRow(_ obligation: FinanceObligation) -> some View {
        let category = obligation.categoryID.flatMap { id in
            categories.first(where: { $0.id == id })
        }
        let accountName = obligation.accountID.flatMap { id in
            accounts.first(where: { $0.id == id })?.name
        }
        let overdue = !obligation.isPaid && Calendar.gregorian().startOfDay(for: obligation.dueDate) < Calendar.gregorian().startOfDay(for: .now)

        return HStack(spacing: 8) {
            Button {
                if !obligation.isPaid {
                    paymentTarget = obligation
                }
            } label: {
                Image(systemName: obligation.isPaid ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(obligation.isPaid ? AppColors.emerald : AppColors.luminousAmber)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(obligation.isPaid)
            .accessibilityLabel(isEnglish ? "Pay obligation" : "دفع الالتزام")

            Button {
                editingObligation = obligation
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(obligation.title)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if overdue {
                                Text(isEnglish ? "Overdue" : "متأخر")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(AppColors.crimson)
                            }

                            if obligation.recurrence != .none {
                                Image(systemName: obligation.recurrence.systemImage)
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.electricIndigo)
                                    .accessibilityLabel(obligation.recurrence.title)
                            }
                        }

                        HStack(spacing: 5) {
                            Text(obligation.dueDate.formatted(
                                .dateTime.day().month(.abbreviated).locale(AppLocale.current)
                            ))
                            if let category {
                                Text("· \(category.displayName)")
                            }
                            if let accountName {
                                Text("· \(accountName)")
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text(FinanceAnalyticsEngine.formattedAmountOrMasked(obligation.amount, hidden: hideAmounts))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button {
                    editingObligation = obligation
                } label: {
                    Label(isEnglish ? "Edit" : "تعديل", systemImage: "pencil")
                }

                if !obligation.isPaid {
                    Button {
                        paymentTarget = obligation
                    } label: {
                        Label(isEnglish ? "Pay" : "دفعت", systemImage: "creditcard")
                    }
                } else if obligation.paidTransactionID == nil {
                    // التزامات ما قبل F3 المدفوعة بلا معاملة: تُلغى حالتها فقط دون حذف أي شيء.
                    Button {
                        markLegacyObligationUnpaid(obligation)
                    } label: {
                        Label(isEnglish ? "Mark as unpaid" : "إلغاء التعليم كمدفوع", systemImage: "arrow.uturn.backward")
                    }
                }

                Button(role: .destructive) {
                    pendingObligationDeletion = obligation
                } label: {
                    Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
                }
            }
        }
    }

    private func markLegacyObligationUnpaid(_ obligation: FinanceObligation) {
        let title = obligation.title
        FinanceDeletionService.setObligationPaid(obligation, isPaid: false, in: context)
        undoNotice = FinanceUndoNotice(
            message: isEnglish ? "“\(title)” marked as unpaid" : "أُلغي تعليم «\(title)» كمدفوع"
        ) {
            FinanceDeletionService.setObligationPaid(obligation, isPaid: true, in: context)
            Task { await FinanceObligationReminder.refresh(in: context) }
        }
        Task { await FinanceObligationReminder.refresh(in: context) }
    }

    private func showObligationPaymentUndo(_ snapshot: FinanceObligationPaymentSnapshot?) {
        guard let snapshot else { return }
        undoNotice = FinanceUndoNotice(
            message: isEnglish ? "Obligation paid" : "تم دفع الالتزام"
        ) {
            try? FinanceDeletionService.undoObligationPayment(snapshot, in: context)
            Task { await FinanceObligationReminder.refresh(in: context) }
        }
        Task { await FinanceObligationReminder.refresh(in: context) }
    }

    private func obligationDeleteMessage(_ obligation: FinanceObligation) -> String {
        if obligation.recurrence != .none {
            return isEnglish
                ? "“\(obligation.title)” will be deleted. Its recurrence chain stops; the next one is created only when you pay. You can undo."
                : "سيُحذف «\(obligation.title)». ستتوقف سلسلة التكرار؛ لا يُولَّد التالي إلا عند الدفع. يمكنك التراجع."
        }
        return isEnglish
            ? "“\(obligation.title)” will be deleted. You can undo."
            : "سيُحذف «\(obligation.title)». يمكنك التراجع."
    }

    private func deleteObligation(_ obligation: FinanceObligation) {
        let snapshot = FinanceDeletionService.deleteObligation(obligation, in: context)
        pendingObligationDeletion = nil
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذف «\(snapshot.label)»",
            snapshot: snapshot,
            in: context,
            onRestored: { Task { await FinanceObligationReminder.refresh(in: context) } }
        )
        Task { await FinanceObligationReminder.refresh(in: context) }
    }

    private func deleteTransaction(_ tx: FinanceTransaction) {
        let snapshot = FinanceDeletionService.deleteTransaction(tx, in: context)
        pendingTransactionDeletion = nil
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذفت «\(snapshot.label)»",
            snapshot: snapshot,
            in: context,
            onRestored: { Task { await FinanceObligationReminder.refresh(in: context) } }
        )
        Task { await FinanceObligationReminder.refresh(in: context) }
    }

    private func showTransactionUndo(_ snapshot: DeletedFinanceSnapshot) {
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذفت «\(snapshot.label)»",
            snapshot: snapshot,
            in: context,
            onRestored: { Task { await FinanceObligationReminder.refresh(in: context) } }
        )
        Task { await FinanceObligationReminder.refresh(in: context) }
    }

    // MARK: - 8. Recent Transactions

    private var recentTransactionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Recent Transactions" : "أحدث المعاملات",
                    systemImage: "list.bullet.rectangle.portrait",
                    tint: AppColors.financeSage,
                    count: transactions.isEmpty ? nil : transactions.count
                )
                Spacer()
                if !transactions.isEmpty {
                    Button(isEnglish ? "View All" : "عرض الكل") {
                        showsTransactionsList = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.financeSage)
                    .buttonStyle(.borderless)
                }
            }

            if transactions.isEmpty {
                Text(isEnglish
                    ? "Record your first income or expense using the buttons above."
                    : "سجّل أول دخل أو مصروف من الأزرار أعلاه، أو استخدم الإدخال الذكي السريع.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(transactions.prefix(15)) { tx in
                    let cat = tx.categoryID.flatMap { id in categories.first(where: { $0.id == id }) }
                    Button {
                        editingTransaction = tx
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: cat?.icon ?? tx.type.systemImage)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(txTint(tx))
                                .frame(width: 32, height: 32)
                                .background(txTint(tx).opacity(0.13), in: Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(tx.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                HStack(spacing: 5) {
                                    if let cat {
                                        Text(cat.displayName)
                                    } else if tx.type == .transfer {
                                        Text(isEnglish ? "Account Transfer" : "تحويل بين الحسابات")
                                    }
                                    if tx.status != .confirmed {
                                        Text("· \(tx.status.title)")
                                            .foregroundStyle(AppColors.luminousAmber)
                                    }
                                    Text("· \(tx.date.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.current)))")
                                }
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                                .lineLimit(1)
                            }

                            Spacer()

                            Text(formattedSignedAmount(tx))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(txTint(tx))
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            editingTransaction = tx
                        } label: {
                            Label(isEnglish ? "Edit" : "تعديل", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            pendingTransactionDeletion = tx
                        } label: {
                            Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .appCard()
    }

    private func txTint(_ tx: FinanceTransaction) -> Color {
        if tx.status != .confirmed { return AppColors.luminousAmber }
        switch tx.type {
        case .income:   return AppColors.emerald
        case .expense:  return AppColors.crimson
        case .transfer: return AppColors.electricIndigo
        }
    }

    private func formattedSignedAmount(_ tx: FinanceTransaction) -> String {
        if hideAmounts { return "••••" }
        let base = FinanceAnalyticsEngine.formattedAmount(tx.amount)
        switch tx.type {
        case .income:   return "+\(base)"
        case .expense:  return "-\(base)"
        case .transfer: return base
        }
    }

    private var privacyLockScreen: some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 46))
                .foregroundStyle(theme.colorIdentity.accent)
            Text(isEnglish ? "Finance Locked" : "قسم المالية محمي")
                .font(AppTypography.sectionTitle)
            Text(authError ?? (isEnglish ? "Authenticate with Face ID or passcode to view your financial details." : "تحقق بالبصمة أو رمز الدخول لعرض بياناتك المالية."))
                .font(.subheadline)
                .foregroundStyle(AppColors.secondaryText)
                .multilineTextAlignment(.center)
            Button {
                authenticateFinance()
            } label: {
                Label(isEnglish ? "Unlock" : "فتح القفل", systemImage: "faceid")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(theme.colorIdentity.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func authenticateFinance() {
        let ctx = LAContext()
        var error: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            let reason = isEnglish ? "Unlock Finance" : "فتح قسم المالية"
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, evalError in
                Task { @MainActor in
                    if success {
                        withAnimation(.snappy) { isUnlocked = true }
                        authError = nil
                    } else {
                        authError = evalError?.localizedDescription
                    }
                }
            }
        } else {
            isUnlocked = true
        }
    }
}

#Preview {
    NavigationStack {
        FinanceView()
            .environment(AppTheme.preview())
            .modelContainer(AppModelContainer.make(inMemory: true))
    }
}
