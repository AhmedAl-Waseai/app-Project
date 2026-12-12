import SwiftUI
import SwiftData

/// التقرير المالي الشهري الكامل مع رسوم بيانية تفاعلية ومقارنة بين أي شهرين ومراجعة غير المصنّف.
struct FinanceMonthlyReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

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
    @State private var undoNotice: FinanceUndoNotice?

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

    private var dailyPoints: [DailyBarPoint] {
        let monthTxs = transactions.filter { selectedMonth.contains($0.date) && $0.type != .transfer }
        let grouped = Dictionary(grouping: monthTxs) {
            Calendar.gregorian().component(.day, from: $0.date)
        }
        return grouped.keys.sorted().map { day in
            let dayTxs = grouped[day] ?? []
            let inc = dayTxs.filter { $0.type == .income && $0.status == .confirmed }.reduce(0) { $0 + $1.amount }
            let exp = dayTxs.filter { $0.type == .expense && $0.status == .confirmed }.reduce(0) { $0 + $1.amount }
            return DailyBarPoint(day: day, income: inc, expense: exp)
        }
    }

    private var savingsRatio: Double {
        guard summary.confirmedIncome > 0 else { return 0 }
        return min(max(summary.netCashFlow / summary.confirmedIncome, 0), 1)
    }

    private let categoryPalette: [Color] = [
        AppColors.electricIndigo,
        AppColors.brightTeal,
        AppColors.luminousAmber,
        AppColors.emberCoral,
        AppColors.goalPlum,
        AppColors.emerald
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                #if os(iOS)
                iPhoneReportHeader
                #endif

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        monthSelectorBar

                        #if os(macOS)
                        HStack(alignment: .top, spacing: AppSpacing.lg) {
                            statementCard
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            if !dailyPoints.isEmpty {
                                dailyCashflowChartCard
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        }

                        if pattern.emphasizesDailyTracking || summary.earningDaysCount > 0 {
                            variableIncomeCard
                        }

                        HStack(alignment: .top, spacing: AppSpacing.lg) {
                            categoryBreakdownCard
                                .frame(maxWidth: .infinity, alignment: .topLeading)

                            VStack(alignment: .leading, spacing: AppSpacing.md) {
                                if !summary.budgetPerformance.isEmpty {
                                    budgetPerformanceCard
                                }
                                monthComparisonCard
                                threeMonthComparisonCard
                                obligationsSummaryCard
                                if summary.uncategorizedCount > 0 {
                                    uncategorizedReviewCard
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        #else
                        statementCard

                        if !dailyPoints.isEmpty {
                            dailyCashflowChartCard
                        }

                        if pattern.emphasizesDailyTracking || summary.earningDaysCount > 0 {
                            variableIncomeCard
                        }

                        categoryBreakdownCard

                        if !summary.budgetPerformance.isEmpty {
                            budgetPerformanceCard
                        }

                        monthComparisonCard
                        threeMonthComparisonCard
                        obligationsSummaryCard

                        if summary.uncategorizedCount > 0 {
                            uncategorizedReviewCard
                        }
                        #endif
                    }
                    #if os(macOS)
                    .appScreenContent(maxWidth: .infinity)
                    #else
                    .appScreenContent(maxWidth: 900)
                    #endif
                }
            }
            .appScreenBackground()
            #if os(macOS)
            .navigationTitle(isEnglish ? "Monthly Financial Report" : "التقرير المالي الشهري")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
            }
            #else
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .sheet(item: $editingTransaction) { tx in
                FinanceTransactionEditorView(initialType: tx.type, editingTransaction: tx) { snapshot in
                    undoNotice = makeFinanceUndoNotice(
                        message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذفت «\(snapshot.label)»",
                        snapshot: snapshot,
                        in: context
                    )
                }
                .appSheetPresentation()
            }
            .financeUndoBanner($undoNotice)
        }
    }

    // MARK: - iPhone Header

    #if os(iOS)
    private var iPhoneReportHeader: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(isEnglish ? "Monthly Financial Report" : "التقرير المالي الشهري")
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.primary)

            Spacer()

            Button {
                dismiss()
            } label: {
                Text(isEnglish ? "Done" : "تم")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.colorIdentity.softTintText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule()
                            .strokeBorder(AppColors.cardStroke, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xs)
    }
    #endif

    // MARK: - Month Selector

    private var monthSelectorBar: some View {
        HStack {
            Button {
                withAnimation(.snappy) {
                    selectedMonth = selectedMonth.addingMonths(-1)
                }
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 36, height: 36)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(0.08) : AppColors.secondarySurface,
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.colorIdentity.softTintText)
                Text(selectedMonth.displayTitle())
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Color.primary)
            }

            Spacer()

            Button {
                withAnimation(.snappy) {
                    selectedMonth = selectedMonth.addingMonths(1)
                }
            } label: {
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 36, height: 36)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(0.08) : AppColors.secondarySurface,
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(reportGlassBackground(glowTint: theme.colorIdentity.accent))
    }

    // MARK: - 1. Visual Hero Statement Card

    private var statementCard: some View {
        let isSurplus = summary.netCashFlow >= 0
        let heroTint = isSurplus ? AppColors.emerald : AppColors.crimson
        let ratioPct = Int((savingsRatio * 100).rounded())
        let maxFlow = max(summary.confirmedIncome, summary.totalExpenses, 1)

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            SectionHeader(
                title: isEnglish ? "Monthly Statement" : "الملخص المالي للشهر",
                systemImage: "doc.text.fill",
                tint: theme.colorIdentity.accent
            )

            HStack(spacing: AppSpacing.lg) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 10)

                    Circle()
                        .trim(from: 0, to: max(savingsRatio, 0.04))
                        .stroke(
                            AngularGradient(
                                colors: isSurplus
                                    ? [AppColors.emerald, AppColors.brightTeal, AppColors.emerald]
                                    : [AppColors.crimson, AppColors.emberCoral, AppColors.crimson],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: heroTint.opacity(0.42), radius: 8)

                    VStack(spacing: 1) {
                        Text("\(ratioPct)٪")
                            .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color.primary)
                        Text(isEnglish ? "Saved" : "نسبة الفائض")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
                .frame(width: 98, height: 98)

                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isEnglish ? "Net Cash Flow" : "صافي التدفق النقدي")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                        Text(FinanceAnalyticsEngine.formattedAmount(summary.netCashFlow))
                            .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(heroTint)
                            .shadow(color: heroTint.opacity(0.35), radius: 6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    flowBarRow(
                        label: isEnglish ? "Income" : "الدخل",
                        amount: summary.confirmedIncome,
                        fraction: summary.confirmedIncome / maxFlow,
                        tint: AppColors.emerald
                    )

                    flowBarRow(
                        label: isEnglish ? "Expenses" : "المصروفات",
                        amount: summary.totalExpenses,
                        fraction: summary.totalExpenses / maxFlow,
                        tint: AppColors.crimson
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            if summary.expectedIncome > 0 || summary.estimatedIncome > 0 {
                statementRow(
                    isEnglish ? "Expected / Estimated (not received)" : "دخل متوقع / تقديري (غير مستلم)",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.expectedIncome + summary.estimatedIncome),
                    tint: AppColors.luminousAmber
                )
            }

            if summary.expectedExpenses > 0 {
                statementRow(
                    isEnglish ? "Expected Expenses (not confirmed)" : "مصروفات متوقعة (غير مؤكدة)",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.expectedExpenses),
                    tint: AppColors.luminousAmber
                )
            }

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
        .padding(16)
        .background(reportGlassBackground(glowTint: heroTint))
    }

    private func flowBarRow(label: String, amount: Double, fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                Spacer()
                Text(FinanceAnalyticsEngine.formattedAmount(amount))
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.75), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(geo.size.width * min(max(fraction, 0), 1), amount > 0 ? 8 : 0))
                        .shadow(color: tint.opacity(0.4), radius: 4)
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - 2. Daily Income vs Expense Bar Chart

    private var dailyCashflowChartCard: some View {
        let maxVal = max(dailyPoints.map { max($0.income, $0.expense) }.max() ?? 1, 1)

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Daily Cashflow Chart" : "حركة الدخل والمصروفات اليومية",
                    systemImage: "chart.bar.fill",
                    tint: AppColors.brightTeal
                )
                Spacer()
                HStack(spacing: 10) {
                    legendDot(title: isEnglish ? "Income" : "دخل", color: AppColors.emerald)
                    legendDot(title: isEnglish ? "Expense" : "مصروف", color: AppColors.emberCoral)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 12) {
                    ForEach(dailyPoints) { pt in
                        VStack(spacing: 6) {
                            HStack(alignment: .bottom, spacing: 3) {
                                if pt.income > 0 {
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [AppColors.emerald, AppColors.brightTeal],
                                                startPoint: .bottom,
                                                endPoint: .top
                                            )
                                        )
                                        .frame(width: 8, height: max(12, 86 * (pt.income / maxVal)))
                                        .shadow(color: AppColors.emerald.opacity(0.4), radius: 4)
                                }
                                if pt.expense > 0 {
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [AppColors.crimson, AppColors.emberCoral],
                                                startPoint: .bottom,
                                                endPoint: .top
                                            )
                                        )
                                        .frame(width: 8, height: max(12, 86 * (pt.expense / maxVal)))
                                        .shadow(color: AppColors.crimson.opacity(0.4), radius: 4)
                                }
                            }
                            .frame(height: 90, alignment: .bottom)

                            Text("\(pt.day)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        .frame(minWidth: 26)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 4)
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.brightTeal))
    }

    private func legendDot(title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppColors.secondaryText)
        }
    }

    // MARK: - 3. Variable Income Summary

    private var variableIncomeCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Daily & Variable Income" : "ملخص الدخل المتغير",
                systemImage: "waveform.path.ecg",
                tint: theme.colorIdentity.accent
            )

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                metricBox(
                    title: isEnglish ? "Earning Days" : "أيام بدخل",
                    value: "\(summary.earningDaysCount)",
                    tint: AppColors.emerald
                )
                metricBox(
                    title: isEnglish ? "Zero / No-Work Days" : "أيام بلا دخل/عمل",
                    value: "\(summary.noWorkOrZeroDaysCount)",
                    tint: AppColors.luminousAmber
                )
                metricBox(
                    title: isEnglish ? "Avg (Earning Days)" : "متوسط أيام العمل",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.averageOnEarningDays),
                    tint: AppColors.brightTeal
                )
                metricBox(
                    title: isEnglish ? "Avg (All Days)" : "المتوسط اليومي العام",
                    value: FinanceAnalyticsEngine.formattedAmount(summary.averageAcrossCalendarDays),
                    tint: AppColors.electricIndigo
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
        .padding(16)
        .background(reportGlassBackground(glowTint: theme.colorIdentity.accent))
    }

    // MARK: - 4. Donut Chart + Category Breakdown

    private var categoryBreakdownCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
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
                HStack(spacing: AppSpacing.lg) {
                    expenseDonutChart
                        .frame(width: 112, height: 112)

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(summary.expensesByCategory.prefix(4).enumerated()), id: \.element.id) { idx, item in
                            let color = item.isUncategorized ? AppColors.luminousAmber : categoryPalette[idx % categoryPalette.count]
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(color)
                                    .frame(width: 8, height: 8)
                                Text(item.categoryName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int(item.sharePercent.rounded()))٪")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundStyle(color)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()

                ForEach(Array(summary.expensesByCategory.enumerated()), id: \.element.id) { idx, item in
                    let barColor = item.isUncategorized ? AppColors.luminousAmber : categoryPalette[idx % categoryPalette.count]
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label(item.categoryName, systemImage: item.icon)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                            Spacer()
                            Text(FinanceAnalyticsEngine.formattedAmount(item.totalAmount))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(barColor)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [barColor.opacity(0.75), barColor],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(geo.size.width * min(1.0, item.sharePercent / 100.0), 8))
                                    .shadow(color: barColor.opacity(0.4), radius: 4)
                            }
                        }
                        .frame(height: 6)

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
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.electricIndigo))
    }

    private var expenseDonutChart: some View {
        let items = summary.expensesByCategory
        let total = max(items.reduce(0) { $0 + $1.totalAmount }, 1)

        var slices: [(start: Double, end: Double, color: Color)] = []
        var cursor = 0.0
        for (idx, item) in items.enumerated() {
            let share = item.totalAmount / total
            let color = item.isUncategorized ? AppColors.luminousAmber : categoryPalette[idx % categoryPalette.count]
            slices.append((cursor, cursor + share, color))
            cursor += share
        }

        return ZStack {
            Circle()
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07), lineWidth: 14)

            ForEach(Array(slices.enumerated()), id: \.offset) { _, slice in
                Circle()
                    .trim(from: slice.start, to: max(slice.end - 0.012, slice.start + 0.01))
                    .stroke(slice.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: slice.color.opacity(0.35), radius: 4)
            }

            VStack(spacing: 1) {
                Text(FinanceAnalyticsEngine.formattedAmount(summary.totalExpenses))
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(isEnglish ? "Total" : "الإجمالي")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(AppColors.secondaryText)
            }
            .padding(.horizontal, 12)
        }
    }

    // MARK: - 5. Budget Performance Gauges

    private var budgetPerformanceCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Budget Performance" : "أداء الميزانيات",
                systemImage: "gauge.with.needle",
                tint: AppColors.brightTeal
            )

            ForEach(summary.budgetPerformance) { item in
                let gaugeTint: Color = item.isOverBudget ? AppColors.crimson : (item.usagePercent >= 80 ? AppColors.luminousAmber : AppColors.brightTeal)
                let pct = Int(item.usagePercent.rounded())

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.categoryName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary)
                        Spacer()
                        Text("\(FinanceAnalyticsEngine.formattedAmount(item.spentAmount)) / \(FinanceAnalyticsEngine.formattedAmount(item.monthlyLimit))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(item.isOverBudget ? AppColors.crimson : AppColors.secondaryText)
                        Text("\(pct)٪")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(gaugeTint)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(gaugeTint.opacity(0.15), in: Capsule())
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [gaugeTint.opacity(0.75), gaugeTint],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(geo.size.width * min(1.0, item.usagePercent / 100.0), item.spentAmount > 0 ? 8 : 0))
                                .shadow(color: gaugeTint.opacity(0.4), radius: 4)
                        }
                    }
                    .frame(height: 7)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.brightTeal))
    }

    // MARK: - 6. Month Comparison

    private var monthComparisonCard: some View {
        let comp = comparison
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Compare With Another Month" : "مقارنة مع شهر آخر",
                    systemImage: "arrow.left.arrow.right",
                    tint: AppColors.goalPlum
                )
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy) { compareMonth = compareMonth.addingMonths(-1) }
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.caption.weight(.bold))
                            .frame(width: 26, height: 26)
                            .background(AppColors.goalPlum.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)

                    Text(compareMonth.displayTitle())
                        .font(.caption.weight(.bold))

                    Button {
                        withAnimation(.snappy) { compareMonth = compareMonth.addingMonths(1) }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.bold))
                            .frame(width: 26, height: 26)
                            .background(AppColors.goalPlum.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(AppColors.goalPlum)
            }

            HStack(spacing: 10) {
                comparisonPill(
                    title: isEnglish ? "Income" : "فرق الدخل",
                    value: comp.incomeDifference,
                    positiveIsGood: true
                )
                comparisonPill(
                    title: isEnglish ? "Expenses" : "فرق المصروفات",
                    value: comp.expenseDifference,
                    positiveIsGood: false
                )
                comparisonPill(
                    title: isEnglish ? "Net Flow" : "فرق الصافي",
                    value: comp.netFlowDifference,
                    positiveIsGood: true
                )
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.goalPlum))
    }

    private var threeMonthComparisonCard: some View {
        let months = FinanceAnalyticsEngine.compareThreeMonths(
            endingAt: selectedMonth,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            budgets: budgets.map(\.snapshot),
            obligations: obligations.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "3-Month Trend" : "مقارنة 3 أشهر متتالية",
                systemImage: "chart.line.uptrend.xyaxis",
                tint: AppColors.brightTeal
            )

            ForEach(months, id: \.month) { item in
                HStack(spacing: 8) {
                    Text(item.month.displayTitle())
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text("+" + FinanceAnalyticsEngine.formattedAmount(item.confirmedIncome))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColors.emerald)

                    Text("-" + FinanceAnalyticsEngine.formattedAmount(item.totalExpenses))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColors.crimson)

                    Text(FinanceAnalyticsEngine.formattedAmount(item.netCashFlow))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(item.netCashFlow >= 0 ? AppColors.emerald : AppColors.crimson)
                }
                .padding(.vertical, 3)
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.brightTeal))
    }

    private var obligationsSummaryCard: some View {
        let obSummary = FinanceAnalyticsEngine.summarizeObligations(obligations)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Obligations Status" : "ملخص الالتزامات",
                systemImage: "calendar.badge.checkmark",
                tint: AppColors.luminousAmber
            )

            HStack(spacing: 10) {
                metricBox(
                    title: isEnglish ? "Paid (30d) · \(obSummary.paidCount)" : "مدفوعة (30ي) · \(obSummary.paidCount)",
                    value: FinanceAnalyticsEngine.formattedAmount(obSummary.paidTotal),
                    tint: AppColors.emerald
                )
                metricBox(
                    title: isEnglish ? "Overdue · \(obSummary.overdueCount)" : "متأخرة · \(obSummary.overdueCount)",
                    value: FinanceAnalyticsEngine.formattedAmount(obSummary.overdueTotal),
                    tint: AppColors.crimson
                )
                metricBox(
                    title: isEnglish ? "Upcoming · \(obSummary.upcomingCount)" : "قادمة · \(obSummary.upcomingCount)",
                    value: FinanceAnalyticsEngine.formattedAmount(obSummary.upcomingTotal),
                    tint: AppColors.luminousAmber
                )
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.luminousAmber))
    }

    private func comparisonPill(title: String, value: Double, positiveIsGood: Bool) -> some View {
        let isGood = positiveIsGood ? value >= 0 : value <= 0
        let tint = value == 0 ? AppColors.secondaryText : (isGood ? AppColors.emerald : AppColors.crimson)
        let arrow = value > 0 ? "arrow.up.right" : (value < 0 ? "arrow.down.right" : "minus")

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: arrow)
                    .font(.system(size: 10, weight: .bold))
                Text(title)
                    .font(.caption2)
            }
            .foregroundStyle(AppColors.secondaryText)

            Text(signedAmount(value))
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(colorScheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 1)
        }
    }

    // MARK: - 7. Uncategorized Review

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
                            .foregroundStyle(Color.primary)
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmount(tx.amount))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                        Image(systemName: "chevron.backward")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(reportGlassBackground(glowTint: AppColors.luminousAmber))
    }

    // MARK: - Helpers

    private func reportGlassBackground(glowTint: Color) -> some View {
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

    private func statementRow(_ title: String, value: String, tint: Color, bold: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(bold ? .subheadline.weight(.bold) : .subheadline)
                .foregroundStyle(bold ? Color.primary : AppColors.secondaryText)
            Spacer()
            Text(value)
                .font(bold ? .subheadline.weight(.bold).monospacedDigit() : .subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
        }
    }

    private func metricBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(colorScheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(tint.opacity(0.22), lineWidth: 1)
        }
    }

    private func signedAmount(_ value: Double) -> String {
        let prefix = value > 0 ? "+" : (value < 0 ? "-" : "")
        return "\(prefix)\(FinanceAnalyticsEngine.formattedAmount(abs(value)))"
    }
}

private struct DailyBarPoint: Identifiable {
    let day: Int
    let income: Double
    let expense: Double
    var id: Int { day }
}
