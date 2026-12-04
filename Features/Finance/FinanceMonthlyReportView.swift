import SwiftUI
import SwiftData

/// التقرير المالي الشهري الكامل والمقارنة بين أي شهرين ومراجعة غير المصنّف.
struct FinanceMonthlyReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var dayStatuses: [FinanceDayStatus]
    @Query private var budgets: [FinanceBudget]
    @Query(sort: \FinanceObligation.dueDate) private var obligations: [FinanceObligation]
    @Query private var accounts: [FinanceAccount]

    @AppStorage(AppSettingsKeys.financeIncomePattern) private var patternRaw = IncomePattern.variableDaily.rawValue

    @State private var selectedMonth = FinanceMonthKey.from(date: .now)
    @State private var compareMonth = FinanceMonthKey.from(date: .now).addingMonths(-1)
    @State private var editingTransaction: FinanceTransaction?

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var pattern: IncomePattern {
        IncomePattern(rawValue: patternRaw) ?? .variableDaily
    }

    private var savingsIDs: Set<UUID> {
        Set(accounts.filter { $0.kind == .savings }.map(\.id))
    }

    private var summary: MonthlyFinancialSummary {
        FinanceAnalyticsEngine.summarizeMonth(
            selectedMonth,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            budgets: budgets.map(\.snapshot),
            obligations: obligations.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )
    }

    private var comparison: FinanceMonthComparison {
        FinanceAnalyticsEngine.compareMonths(
            first: compareMonth,
            second: selectedMonth,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            budgets: budgets.map(\.snapshot),
            obligations: obligations.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    monthSelectorBar
                    statementCard
                    if pattern.emphasizesDailyTracking || summary.earningDaysCount > 0 {
                        variableIncomeCard
                    }
                    categoryBreakdownCard
                    if !summary.budgetPerformance.isEmpty {
                        budgetPerformanceCard
                    }
                    monthComparisonCard
                    if summary.uncategorizedCount > 0 {
                        uncategorizedReviewCard
                    }
                }
                .appScreenContent(maxWidth: 900)
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Monthly Financial Report" : "التقرير المالي الشهري")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
            }
            .sheet(item: $editingTransaction) { tx in
                FinanceTransactionEditorView(initialType: tx.type, editingTransaction: tx)
                    .appSheetPresentation()
            }
        }
    }

    private var monthSelectorBar: some View {
        HStack {
            Button {
                selectedMonth = selectedMonth.addingMonths(-1)
            } label: {
                Image(systemName: "chevron.backward")
                    .frame(width: 34, height: 34)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            Text(selectedMonth.displayTitle())
                .font(.headline.weight(.bold))

            Spacer()

            Button {
                selectedMonth = selectedMonth.addingMonths(1)
            } label: {
                Image(systemName: "chevron.forward")
                    .frame(width: 34, height: 34)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: 12)
    }

    private var statementCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Monthly Statement" : "الملخص المالي للشهر",
                systemImage: "doc.text.fill",
                tint: AppColors.financeSage
            )

            statementRow(
                isEnglish ? "Confirmed Income" : "الدخل المؤكد المستلم",
                value: FinanceAnalyticsEngine.formattedAmount(summary.confirmedIncome),
                tint: AppColors.emerald
            )

            if summary.expectedIncome > 0 || summary.estimatedIncome > 0 {
                statementRow(
                    isEnglish ? "Expected / Estimated (not received)" : "دخل متوقع / تقديري (غير مستلم)",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.expectedIncome + summary.estimatedIncome),
                    tint: AppColors.luminousAmber
                )
            }

            statementRow(
                isEnglish ? "Total Expenses" : "إجمالي المصروفات",
                value: FinanceAnalyticsEngine.formattedAmount(summary.totalExpenses),
                tint: AppColors.crimson
            )

            Divider()

            statementRow(
                isEnglish ? "Net Cash Flow" : "صافي التدفق النقدي",
                value: FinanceAnalyticsEngine.formattedAmount(summary.netCashFlow),
                tint: summary.netCashFlow >= 0 ? AppColors.emerald : AppColors.crimson,
                bold: true
            )

            if summary.totalTransfers > 0 || summary.savingsTransfers > 0 {
                statementRow(
                    isEnglish ? "Transfers & Savings (excluded from spending)" : "التحويلات والادخار (مستثناة من المصروفات)",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.totalTransfers),
                    tint: AppColors.electricIndigo
                )
            }

            if summary.upcomingObligationsTotal > 0 {
                statementRow(
                    isEnglish ? "Upcoming Obligations (\(summary.upcomingObligationsCount))" : "التزامات قادمة (\(summary.upcomingObligationsCount))",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.upcomingObligationsTotal),
                    tint: AppColors.luminousAmber
                )
            }
        }
        .appCard()
    }

    private var variableIncomeCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Daily & Variable Income" : "ملخص الدخل المتغير",
                systemImage: "waveform.path.ecg",
                tint: AppColors.financeSage
            )

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                metricBox(
                    title: isEnglish ? "Earning Days" : "أيام بدخل",
                    value: "\(summary.earningDaysCount)"
                )
                metricBox(
                    title: isEnglish ? "Zero / No-Work Days" : "أيام بلا دخل/عمل",
                    value: "\(summary.noWorkOrZeroDaysCount)"
                )
                metricBox(
                    title: isEnglish ? "Avg (Earning Days)" : "متوسط أيام العمل",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.averageOnEarningDays)
                )
                metricBox(
                    title: isEnglish ? "Avg (All Days)" : "المتوسط اليومي العام",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.averageAcrossCalendarDays)
                )
            }

            if let high = summary.highestEarningDay {
                statementRow(
                    isEnglish ? "Highest Earning Day (\(high.dayKey))" : "أعلى يوم دخل (\(high.dayKey))",
                    value: FinanceAnalyticsEngine.formattedAmount(high.confirmedAmount),
                    tint: AppColors.emerald
                )
            }
            if let low = summary.lowestEarningDay, summary.earningDaysCount > 1 {
                statementRow(
                    isEnglish ? "Lowest Earning Day (\(low.dayKey))" : "أقل يوم دخل (\(low.dayKey))",
                    value: FinanceAnalyticsEngine.formattedAmount(low.confirmedAmount),
                    tint: AppColors.secondaryText
                )
            }

            if summary.conservativeMonthlyBudgetEstimate > 0 {
                Text(isEnglish
                    ? "Conservative budget estimate (based on actual history): \(FinanceAnalyticsEngine.formattedAmount(summary.conservativeMonthlyBudgetEstimate))"
                    : "تقدير ميزانية متحفظة مبنية على دخلك الفعلي: \(FinanceAnalyticsEngine.formattedAmount(summary.conservativeMonthlyBudgetEstimate))")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
        .appCard()
    }

    private var categoryBreakdownCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Expenses by Category" : "تصنيف المصروفات الشهري",
                systemImage: "chart.pie.fill",
                tint: AppColors.electricIndigo
            )

            if summary.expensesByCategory.isEmpty {
                Text(isEnglish ? "No expenses recorded in this month." : "لا توجد مصروفات مسجلة في هذا الشهر.")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(summary.expensesByCategory) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label(item.categoryName, systemImage: item.icon)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(FinanceAnalyticsEngine.formattedAmount(item.totalAmount))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                        }

                        ProgressBar(fraction: min(1.0, item.sharePercent / 100.0), tint: item.isUncategorized ? AppColors.luminousAmber : AppColors.electricIndigo, height: 5)

                        HStack {
                            Text(isEnglish ? "\(item.transactionCount) transactions · \(Int(item.sharePercent.rounded()))%" : "\(item.transactionCount) معاملات · \(Int(item.sharePercent.rounded()))٪")
                            Spacer()
                            if !item.largestExpenseTitle.isEmpty {
                                Text(isEnglish ? "Largest: \(item.largestExpenseTitle)" : "الأكبر: \(item.largestExpenseTitle)")
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .appCard()
    }

    private var budgetPerformanceCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Budget Performance" : "أداء الميزانيات",
                systemImage: "gauge.with.needle",
                tint: AppColors.brightTeal
            )

            ForEach(summary.budgetPerformance) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.categoryName)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(FinanceAnalyticsEngine.formattedAmount(item.spentAmount)) / \(FinanceAnalyticsEngine.formattedAmount(item.monthlyLimit))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(item.isOverBudget ? AppColors.crimson : AppColors.secondaryText)
                    }
                    ProgressBar(
                        fraction: min(1.0, item.usagePercent / 100.0),
                        tint: item.isOverBudget ? AppColors.crimson : AppColors.brightTeal,
                        height: 6
                    )
                }
                .padding(.vertical, 3)
            }
        }
        .appCard()
    }

    private var monthComparisonCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Compare With Another Month" : "مقارنة مع شهر آخر",
                    systemImage: "arrow.left.arrow.right",
                    tint: AppColors.goalPlum
                )
                Spacer()
                HStack(spacing: 6) {
                    Button {
                        compareMonth = compareMonth.addingMonths(-1)
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.caption)
                    }
                    Text(compareMonth.displayTitle())
                        .font(.caption.weight(.semibold))
                    Button {
                        compareMonth = compareMonth.addingMonths(1)
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption)
                    }
                }
                .foregroundStyle(AppColors.goalPlum)
            }

            let comp = comparison
            statementRow(
                isEnglish ? "Income Difference" : "فرق الدخل",
                value: signedAmount(comp.incomeDifference),
                tint: comp.incomeDifference >= 0 ? AppColors.emerald : AppColors.crimson
            )
            statementRow(
                isEnglish ? "Expense Difference" : "فرق المصروفات",
                value: signedAmount(comp.expenseDifference),
                tint: comp.expenseDifference <= 0 ? AppColors.emerald : AppColors.crimson
            )
            statementRow(
                isEnglish ? "Net Flow Difference" : "فرق صافي التدفق",
                value: signedAmount(comp.netFlowDifference),
                tint: comp.netFlowDifference >= 0 ? AppColors.emerald : AppColors.crimson,
                bold: true
            )
        }
        .appCard()
    }

    private var uncategorizedReviewCard: some View {
        let monthUncategorized = transactions.filter { tx in
            selectedMonth.contains(tx.date)
                && tx.type != .transfer
                && (tx.categoryID == nil || categories.first(where: { $0.id == tx.categoryID })?.isUncategorized == true)
        }

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Review Uncategorized" : "مراجعة المعاملات غير المصنّفة",
                systemImage: "tray.full.fill",
                tint: AppColors.luminousAmber,
                count: monthUncategorized.count
            )

            ForEach(monthUncategorized.prefix(10)) { tx in
                Button {
                    editingTransaction = tx
                } label: {
                    HStack {
                        Text(tx.title)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmount(tx.amount))
                            .font(.subheadline.monospacedDigit())
                        Image(systemName: "chevron.forward")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .appCard()
    }

    private func statementRow(_ title: String, value: String, tint: Color, bold: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(bold ? .subheadline.weight(.bold) : .subheadline)
                .foregroundStyle(bold ? .primary : AppColors.secondaryText)
            Spacer()
            Text(value)
                .font(bold ? .subheadline.weight(.bold).monospacedDigit() : .subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
        }
    }

    private func metricBox(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func signedAmount(_ value: Double) -> String {
        let prefix = value > 0 ? "+" : (value < 0 ? "-" : "")
        return "\(prefix)\(FinanceAnalyticsEngine.formattedAmount(abs(value)))"
    }
}
