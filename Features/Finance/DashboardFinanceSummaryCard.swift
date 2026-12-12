import SwiftUI
import SwiftData

/// بطاقة ملخص مالية مدمجة في الشاشة الرئيسية: الميزانية اليومية، توقع الدخل، وتذكير تسجيل اليومية.
struct DashboardFinanceSummaryCard: View {
    @Environment(\.modelContext) private var context
    let transactions: [FinanceTransaction]
    let categories: [FinanceCategory]
    let accounts: [FinanceAccount]
    var dayStatuses: [FinanceDayStatus] = []
    var obligations: [FinanceObligation] = []
    let incomePatternRaw: String
    let onOpenFinance: () -> Void
    let onAddIncome: () -> Void
    let onAddExpense: () -> Void

    @AppStorage(AppSettingsKeys.financeHideAmounts) private var hideAmounts = false

    private var isEnglish: Bool { AppLanguage.current() == .english }
    private var pattern: IncomePattern { IncomePattern(rawValue: incomePatternRaw) ?? .variableDaily }
    private var currentMonth: FinanceMonthKey { FinanceMonthKey.from(date: .now) }
    private var todayKey: String { DayKey.today(calendar: .gregorian()).rawValue }

    private var summary: MonthlyFinancialSummary {
        let savingsIDs = Set(accounts.filter { $0.kind == .savings }.map(\.id))
        return FinanceAnalyticsEngine.summarizeMonth(
            currentMonth,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            obligations: obligations.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )
    }

    private var liquidBalance: Double {
        accounts
            .filter { !$0.isArchived && $0.kind != .savings }
            .reduce(0.0) { $0 + FinanceStoreService.currentBalance(for: $1, transactions: transactions) }
    }

    private var unpaidObligationsThisMonth: Double {
        obligations
            .filter { !$0.isPaid && currentMonth.contains($0.dueDate) }
            .reduce(0.0) { $0 + $1.amount }
    }

    private var dailyBudget: (dailyAmount: Double, remainingDays: Int, availableTotal: Double) {
        FinanceAnalyticsEngine.dailySpendableBudget(
            liquidBalance: liquidBalance,
            unpaidObligations: unpaidObligationsThisMonth
        )
    }

    private var incomeRange: (low: Double, high: Double, loggedDaysCount: Int)? {
        guard pattern.emphasizesDailyTracking else { return nil }
        return FinanceAnalyticsEngine.expectedMonthlyIncomeRange(
            transactions: transactions.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            month: currentMonth
        )
    }

    private var needsDailyWageReminder: Bool {
        guard pattern.emphasizesDailyTracking else { return false }
        let hasTodayIncome = transactions.contains {
            $0.type == .income && $0.status == .confirmed && $0.dayKey == todayKey
        }
        let hasTodayStatus = dayStatuses.contains { $0.dayKey == todayKey && $0.status != .notRecorded }
        return !hasTodayIncome && !hasTodayStatus
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpenFinance) {
                HStack(spacing: 10) {
                    Image(systemName: "creditcard.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppColors.financeGold)
                        .frame(width: 34, height: 34)
                        .background(AppColors.financeGold.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(isEnglish ? "Finance This Month" : "مالية هذا الشهر")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)

                        let incText = FinanceAnalyticsEngine.formattedAmountOrMasked(summary.confirmedIncome, hidden: hideAmounts)
                        let expText = FinanceAnalyticsEngine.formattedAmountOrMasked(summary.totalExpenses, hidden: hideAmounts)
                        Text(isEnglish
                            ? "Income: \(incText) · Expenses: \(expText)"
                            : "الدخل: \(incText) · المصروفات: \(expText)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }

                    Spacer(minLength: 0)

                    Button {
                        withAnimation(.snappy) { hideAmounts.toggle() }
                    } label: {
                        Image(systemName: hideAmounts ? "eye.slash.fill" : "eye.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(hideAmounts ? "إظهار المبالغ" : "إخفاء المبالغ")

                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.secondaryText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // الميزانية اليومية المتاحة + كيف حُسب
            if liquidBalance > 0 || unpaidObligationsThisMonth > 0 {
                let budget = dailyBudget
                let dailyStr = FinanceAnalyticsEngine.formattedAmountOrMasked(max(0, budget.dailyAmount), hidden: hideAmounts)
                let availStr = FinanceAnalyticsEngine.formattedAmountOrMasked(budget.availableTotal, hidden: hideAmounts)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.brightTeal)
                        Text(isEnglish ? "Daily Spendable: \(dailyStr)" : "المتاح اليومي: \(dailyStr)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(budget.dailyAmount >= 0 ? AppColors.brightTeal : AppColors.crimson)
                        Spacer()
                    }
                    Text(isEnglish
                        ? "How it's calculated: (\(availStr) available) ÷ \(budget.remainingDays) days"
                        : "كيف حُسب: (\(availStr) متاح بعد الالتزامات) ÷ \(budget.remainingDays) أيام")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(AppColors.brightTeal.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // نطاق الدخل الشهري المتوقع (عند >= 14 يوماً مسجلاً)
            if let range = incomeRange {
                let lowStr = FinanceAnalyticsEngine.formattedAmountOrMasked(range.low, hidden: hideAmounts)
                let highStr = FinanceAnalyticsEngine.formattedAmountOrMasked(range.high, hidden: hideAmounts)
                HStack(spacing: 6) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.emerald)
                    Text(isEnglish
                        ? "Expected monthly range: \(lowStr) – \(highStr)"
                        : "نطاق الدخل المتوقع: \(lowStr) – \(highStr)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColors.emerald)
                        .lineLimit(1)
                    Spacer()
                }
            }

            // تذكير «سجّل يوميتك» لأصحاب الدخل اليومي المتغير
            if needsDailyWageReminder {
                HStack(spacing: 8) {
                    Image(systemName: "sun.max.fill")
                        .font(.caption2)
                        .foregroundStyle(AppColors.luminousAmber)
                    Text(isEnglish ? "Log today's wage" : "سجّل يوميتك اليوم")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Button(isEnglish ? "Add Income" : "+ دخل") {
                        onAddIncome()
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.emerald)
                    .buttonStyle(.plain)

                    Button(isEnglish ? "No Work" : "بدون عمل") {
                        FinanceStoreService.markVariableDayStatus(dayKey: todayKey, status: .noWork, in: context)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(AppColors.luminousAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(spacing: 8) {
                Button(action: onAddIncome) {
                    Label(isEnglish ? "+ Income" : "+ إضافة دخل", systemImage: "arrow.down.left")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.emerald)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(AppColors.emerald.opacity(0.14), in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(AppColors.emerald.opacity(0.28), lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)

                Button(action: onAddExpense) {
                    Label(isEnglish ? "- Expense" : "- تسجيل مصروف", systemImage: "arrow.up.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.emberCoral)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(AppColors.emberCoral.opacity(0.14), in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(AppColors.emberCoral.opacity(0.28), lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .appCard(padding: 14, cornerRadius: 20, glowTint: AppColors.financeGold)
    }
}
