import SwiftUI

/// بطاقة ملخص مالية مدمجة في الشاشة الرئيسية.
struct DashboardFinanceSummaryCard: View {
    let transactions: [FinanceTransaction]
    let categories: [FinanceCategory]
    let accounts: [FinanceAccount]
    let incomePatternRaw: String
    let onOpenFinance: () -> Void
    let onAddIncome: () -> Void
    let onAddExpense: () -> Void

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var summary: MonthlyFinancialSummary {
        let month = FinanceMonthKey.from(date: .now)
        let savingsIDs = Set(accounts.filter { $0.kind == .savings }.map(\.id))
        let pattern = IncomePattern(rawValue: incomePatternRaw) ?? .variableDaily
        return FinanceAnalyticsEngine.summarizeMonth(
            month,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onOpenFinance) {
                    HStack(spacing: 10) {
                        Image(systemName: "banknote.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppColors.financeSage)
                            .frame(width: 34, height: 34)
                            .background(AppColors.financeSage.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(isEnglish ? "Finance This Month" : "مالية هذا الشهر")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(isEnglish
                                ? "Income: \(FinanceAnalyticsEngine.formattedAmount(summary.confirmedIncome)) · Expenses: \(FinanceAnalyticsEngine.formattedAmount(summary.totalExpenses))"
                                : "الدخل: \(FinanceAnalyticsEngine.formattedAmount(summary.confirmedIncome)) · المصروفات: \(FinanceAnalyticsEngine.formattedAmount(summary.totalExpenses))")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button(action: onAddIncome) {
                        Text(isEnglish ? "+ Income" : "+ دخل")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.financeSage)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(AppColors.financeSage.opacity(0.13), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onAddExpense) {
                        Text(isEnglish ? "- Expense" : "- مصروف")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.crimson)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(AppColors.crimson.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .appCard(padding: 12)
    }
}
