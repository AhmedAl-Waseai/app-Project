import SwiftUI
import SwiftData

/// القسم الرئيسي للمالية والدخل المتغير والتصنيف الذكي والملخص الشهري.
struct FinanceView: View {
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var dayStatuses: [FinanceDayStatus]
    @Query private var budgets: [FinanceBudget]
    @Query(sort: \FinanceObligation.dueDate) private var obligations: [FinanceObligation]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    @AppStorage(AppSettingsKeys.financeIncomePattern) private var patternRaw = IncomePattern.variableDaily.rawValue
    @AppStorage(AppSettingsKeys.financeHasCompletedSetup) private var hasCompletedSetup = false

    @State private var showsSetup = false
    @State private var showsQuickEntry = false
    @State private var showsMonthlyReport = false
    @State private var editorTargetType: FinanceTransactionType?
    @State private var editingTransaction: FinanceTransaction?
    @State private var newObligationTitle = ""
    @State private var newObligationAmount = ""
    @State private var showsObligationAdder = false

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
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                primaryActionsHeader
                monthlyHeroCard

                if pattern.emphasizesDailyTracking {
                    variableDailyTrackerCard
                }

                if !insights.isEmpty {
                    insightsCard
                }

                #if os(macOS)
                HStack(alignment: .top, spacing: AppSpacing.lg) {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        monthlyCategoriesPreviewCard
                        obligationsCard
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        accountsCard
                        recentTransactionsCard
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                #else
                monthlyCategoriesPreviewCard
                accountsCard
                obligationsCard
                recentTransactionsCard
                #endif
            }
            .appScreenContent(maxWidth: 1080)
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.finance.title, displayMode: .large)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(isEnglish ? "Quick Entry" : "إدخال ذكي", systemImage: "sparkles") {
                    showsQuickEntry = true
                }
                Button(isEnglish ? "Monthly Report" : "التقرير الشهري", systemImage: "chart.bar.doc.horizontal") {
                    showsMonthlyReport = true
                }
                Button(isEnglish ? "Setup" : "إعداد الملف المالي", systemImage: "slider.horizontal.3") {
                    showsSetup = true
                }
            }
        }
        .onAppear {
            FinanceStoreService.ensureDefaultsSeeded(in: context)
        }
        .sheet(isPresented: $showsSetup) {
            FinanceSetupSheet()
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsQuickEntry) {
            FinanceQuickEntryView()
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsMonthlyReport) {
            FinanceMonthlyReportView()
                .appSheetPresentation()
        }
        .sheet(item: Binding(
            get: { editorTargetType.map { SheetTypeWrapper(type: $0) } },
            set: { if $0 == nil { editorTargetType = nil } }
        )) { wrapper in
            FinanceTransactionEditorView(initialType: wrapper.type)
                .appSheetPresentation()
        }
        .sheet(item: $editingTransaction) { tx in
            FinanceTransactionEditorView(initialType: tx.type, editingTransaction: tx)
                .appSheetPresentation()
        }
    }

    private struct SheetTypeWrapper: Identifiable {
        let type: FinanceTransactionType
        var id: String { type.rawValue }
    }

    // MARK: - 1. Primary Actions (Add Income / Add Expense + Smart Quick Entry)

    private var primaryActionsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    editorTargetType = .income
                } label: {
                    Label(isEnglish ? "Add Income" : "إضافة دخل", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(AppColors.financeSage, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    editorTargetType = .expense
                } label: {
                    Label(isEnglish ? "Add Expense" : "إضافة مصروف", systemImage: "minus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppColors.crimson)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(AppColors.crimson.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Button {
                    showsQuickEntry = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(AppColors.financeSage)
                        Text(isEnglish ? "Smart Quick Entry (e.g., Petrol 5000)" : "إدخال ذكي سريع (مثال: بنزين 5000)...")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(AppColors.cardStroke, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    editorTargetType = .transfer
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppColors.electricIndigo)
                        .frame(width: 40, height: 40)
                        .background(AppColors.electricIndigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Transfer between accounts" : "تحويل بين الحسابات")
            }

            if !hasCompletedSetup {
                Button {
                    showsSetup = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: pattern.systemImage)
                            .foregroundStyle(AppColors.financeSage)
                        Text(isEnglish ? "Pattern: \(pattern.title) — Tap to customize" : "نمط الدخل الحالي: \(pattern.title) — اضغط للتخصيص")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.financeSage)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.caption2)
                            .foregroundStyle(AppColors.financeSage)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(AppColors.financeSage.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 2. Monthly Hero Card

    private var monthlyHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currentMonth.displayTitle())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                    Text(isEnglish ? "Net Cash Flow" : "صافي التدفق الشهري")
                        .font(.headline.weight(.bold))
                }
                Spacer()
                Button {
                    showsMonthlyReport = true
                } label: {
                    Label(isEnglish ? "Full Report" : "التقرير الكامل", systemImage: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.financeSage)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppColors.financeSage.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Text(FinanceAnalyticsEngine.formattedAmount(summary.netCashFlow))
                .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(summary.netCashFlow >= 0 ? AppColors.emerald : AppColors.crimson)

            HStack(spacing: 12) {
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
            }
        }
        .appCard()
    }

    private func summaryPill(title: String, amount: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
            Text(FinanceAnalyticsEngine.formattedAmount(amount))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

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
                        ? FinanceAnalyticsEngine.formattedAmount(todayIncome)
                        : (todayStatus?.title ?? (isEnglish ? "Not recorded yet" : "لم يُسجّل اليوم بعد")))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(todayIncome > 0 ? AppColors.emerald : .primary)

                    Text(isEnglish
                        ? "This week: \(FinanceAnalyticsEngine.formattedAmount(summary.weeklyConfirmedIncome)) · Avg earning day: \(FinanceAnalyticsEngine.formattedAmount(summary.averageOnEarningDays))"
                        : "هذا الأسبوع: \(FinanceAnalyticsEngine.formattedAmount(summary.weeklyConfirmedIncome)) · متوسط يوم العمل: \(FinanceAnalyticsEngine.formattedAmount(summary.averageOnEarningDays))")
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
                    HStack {
                        Label(item.categoryName, systemImage: item.icon)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmount(item.totalAmount))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                }
            }
        }
        .appCard()
    }

    // MARK: - 6. Personal Accounts & Transfers

    private var accountsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Accounts" : "الحسابات الشخصية",
                    systemImage: "wallet.bifold.fill",
                    tint: AppColors.brightTeal
                )
                Spacer()
                Button(isEnglish ? "Transfer" : "تحويل") {
                    editorTargetType = .transfer
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.electricIndigo)
                .buttonStyle(.borderless)
            }

            ForEach(accounts.filter { !$0.isArchived }) { acc in
                let balance = FinanceStoreService.currentBalance(for: acc, transactions: transactions)
                HStack {
                    Label(acc.name, systemImage: acc.kind.systemImage)
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text(FinanceAnalyticsEngine.formattedAmount(balance))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(balance >= 0 ? Color.primary : AppColors.crimson)
                }
            }
        }
        .appCard()
    }

    // MARK: - 7. Upcoming Obligations

    private var obligationsCard: some View {
        let pending = obligations.filter { !$0.isPaid }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Upcoming Obligations" : "الالتزامات القادمة",
                    systemImage: "calendar.badge.exclamationmark",
                    tint: AppColors.luminousAmber,
                    count: pending.isEmpty ? nil : pending.count
                )
                Spacer()
                Button {
                    withAnimation(.snappy) { showsObligationAdder.toggle() }
                } label: {
                    Image(systemName: showsObligationAdder ? "xmark.circle.fill" : "plus.circle.fill")
                        .foregroundStyle(AppColors.luminousAmber)
                }
                .buttonStyle(.plain)
            }

            if showsObligationAdder {
                HStack(spacing: 8) {
                    TextField(isEnglish ? "Title" : "الالتزام", text: $newObligationTitle)
                        .textFieldStyle(.roundedBorder)
                    TextField(isEnglish ? "Amount" : "المبلغ", text: $newObligationAmount)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    Button(isEnglish ? "Add" : "إضافة") {
                        addObligation()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.financeSage)
                }
            }

            if pending.isEmpty {
                Text(isEnglish ? "No upcoming obligations." : "لا توجد التزامات مالية معلّقة.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(pending.prefix(4)) { ob in
                    HStack {
                        Button {
                            ob.isPaid = true
                            try? context.save()
                        } label: {
                            Image(systemName: "circle")
                                .foregroundStyle(AppColors.luminousAmber)
                        }
                        .buttonStyle(.plain)

                        Text(ob.title)
                            .font(.subheadline)
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmount(ob.amount))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                }
            }
        }
        .appCard()
    }

    private func addObligation() {
        let trimmed = newObligationTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let amt = Double(FinanceQuickEntryParser.convertArabicIndicDigits(newObligationAmount)) ?? 0
        guard !trimmed.isEmpty, amt > 0 else { return }
        context.insert(FinanceObligation(title: trimmed, amount: amt))
        try? context.save()
        newObligationTitle = ""
        newObligationAmount = ""
        showsObligationAdder = false
    }

    // MARK: - 8. Recent Transactions

    private var recentTransactionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: isEnglish ? "Recent Transactions" : "أحدث المعاملات",
                systemImage: "list.bullet.rectangle.portrait",
                tint: AppColors.financeSage,
                count: transactions.isEmpty ? nil : transactions.count
            )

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
                                    if tx.type == .income && tx.status != .confirmed {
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
                }
            }
        }
        .appCard()
    }

    private func txTint(_ tx: FinanceTransaction) -> Color {
        switch tx.type {
        case .income:   tx.status == .confirmed ? AppColors.emerald : AppColors.luminousAmber
        case .expense:  AppColors.crimson
        case .transfer: AppColors.electricIndigo
        }
    }

    private func formattedSignedAmount(_ tx: FinanceTransaction) -> String {
        let base = FinanceAnalyticsEngine.formattedAmount(tx.amount)
        switch tx.type {
        case .income:   return "+\(base)"
        case .expense:  return "-\(base)"
        case .transfer: return base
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
