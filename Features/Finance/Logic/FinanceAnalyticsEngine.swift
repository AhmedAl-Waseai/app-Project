import Foundation

/// لقطة خفيفة للمعاملة المالية تُستخدم في المحركات التحليلية والاختبارات.
nonisolated struct FinanceTransactionSnapshot: Identifiable, Equatable, Sendable {
    let id: UUID
    let type: FinanceTransactionType
    let status: FinanceConfirmationStatus
    let amount: Double
    let date: Date
    let dayKey: String
    let title: String
    let categoryID: UUID?
    let subcategoryName: String
    let accountID: UUID?
    let targetAccountID: UUID?
    let workType: String
    let jobsCount: Int?
    let hoursWorked: Double?

    var day: DayKey? { DayKey(rawValue: dayKey) }
}

nonisolated struct FinanceDayStatusSnapshot: Equatable, Sendable {
    let dayKey: String
    let status: VariableDayStatusKind
}

nonisolated struct FinanceBudgetSnapshot: Equatable, Sendable {
    let categoryID: UUID
    let monthlyLimit: Double
    let isEnabled: Bool
}

nonisolated struct FinanceObligationSnapshot: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let amount: Double
    let dueDate: Date
    let isPaid: Bool
}

/// معرف شهر ميلادي (`year`, `month`) يعمل بأمان عبر نهايات الشهور والسنوات.
nonisolated struct FinanceMonthKey: Hashable, Comparable, Identifiable, Sendable {
    let year: Int
    let month: Int

    var id: String { String(format: "%04d-%02d", year, month) }

    static func < (lhs: FinanceMonthKey, rhs: FinanceMonthKey) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        return lhs.month < rhs.month
    }

    static func from(date: Date, calendar: Calendar = .gregorian()) -> FinanceMonthKey {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return FinanceMonthKey(year: comps.year ?? 2026, month: comps.month ?? 1)
    }

    func addingMonths(_ delta: Int, calendar: Calendar = .gregorian()) -> FinanceMonthKey {
        let start = startDate(calendar: calendar)
        let shifted = calendar.date(byAdding: .month, value: delta, to: start) ?? start
        return Self.from(date: shifted, calendar: calendar)
    }

    func startDate(calendar: Calendar = .gregorian()) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
    }

    func dayCount(calendar: Calendar = .gregorian()) -> Int {
        calendar.range(of: .day, in: .month, for: startDate(calendar: calendar))?.count ?? 30
    }

    func contains(_ date: Date, calendar: Calendar = .gregorian()) -> Bool {
        let other = Self.from(date: date, calendar: calendar)
        return other == self
    }

    func displayTitle(locale: Locale = AppLocale.current, calendar: Calendar = .gregorian()) -> String {
        startDate(calendar: calendar).formatted(.dateTime.month(.wide).year().locale(locale))
    }
}

nonisolated struct CategorySpendingSummary: Identifiable, Equatable, Sendable {
    var id: UUID { categoryID ?? UUID() }
    let categoryID: UUID?
    let categoryName: String
    let icon: String
    let colorName: String
    let totalAmount: Double
    let transactionCount: Int
    let largestExpenseAmount: Double
    let largestExpenseTitle: String
    let sharePercent: Double
    let isUncategorized: Bool
}

nonisolated struct DailyIncomeBreakdown: Identifiable, Equatable, Sendable {
    var id: String { dayKey }
    let dayKey: String
    let confirmedAmount: Double
    let entryCount: Int
    let explicitStatus: VariableDayStatusKind
    let primaryWorkType: String
    let totalJobs: Int
    let totalHours: Double
}

nonisolated struct SourceIncomeSummary: Identifiable, Equatable, Sendable {
    var id: String { sourceName }
    let sourceName: String
    let totalAmount: Double
    let entryCount: Int
    let sharePercent: Double
}

nonisolated struct BudgetPerformanceItem: Identifiable, Equatable, Sendable {
    var id: UUID { categoryID }
    let categoryID: UUID
    let categoryName: String
    let monthlyLimit: Double
    let spentAmount: Double
    var remainingAmount: Double { monthlyLimit - spentAmount }
    var usagePercent: Double { monthlyLimit > 0 ? (spentAmount / monthlyLimit) * 100.0 : 0 }
    var isOverBudget: Bool { spentAmount > monthlyLimit }
}

nonisolated struct MonthlyFinancialSummary: Equatable, Sendable {
    let month: FinanceMonthKey
    let confirmedIncome: Double
    let expectedIncome: Double
    let estimatedIncome: Double
    let totalExpenses: Double
    let netCashFlow: Double
    let totalTransfers: Double
    let savingsTransfers: Double
    let weeklyConfirmedIncome: Double

    // تحليلات الدخل المتغير
    let earningDaysCount: Int
    let noWorkOrZeroDaysCount: Int
    let averageOnEarningDays: Double
    let averageAcrossCalendarDays: Double
    let highestEarningDay: DailyIncomeBreakdown?
    let lowestEarningDay: DailyIncomeBreakdown?
    let dailyIncomeHistory: [DailyIncomeBreakdown]
    let incomeBySource: [SourceIncomeSummary]

    // تصنيف المصروفات
    let expensesByCategory: [CategorySpendingSummary]
    let highestSpendingCategory: CategorySpendingSummary?
    let uncategorizedCount: Int

    // الميزانيات والالتزامات
    let budgetPerformance: [BudgetPerformanceItem]
    let upcomingObligationsTotal: Double
    let upcomingObligationsCount: Int

    // المقارنة مع الشهر السابق
    let previousMonthIncome: Double
    let previousMonthExpenses: Double
    let incomeChangePercent: Double?
    let expenseChangePercent: Double?

    // ميزانية الدخل المتغير الواقعية
    let conservativeMonthlyBudgetEstimate: Double
    let suggestedEmergencyReserveTarget: Double
}

nonisolated struct FinanceMonthComparison: Equatable, Sendable {
    let first: MonthlyFinancialSummary
    let second: MonthlyFinancialSummary
    var incomeDifference: Double { second.confirmedIncome - first.confirmedIncome }
    var expenseDifference: Double { second.totalExpenses - first.totalExpenses }
    var netFlowDifference: Double { second.netCashFlow - first.netCashFlow }
}

nonisolated struct FinanceInsightItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let isWarning: Bool
}

/// محرك التحليلات المالية والملخص الشهري والأنماط الذكية.
nonisolated enum FinanceAnalyticsEngine {

    static func summarizeMonth(
        _ month: FinanceMonthKey,
        transactions: [FinanceTransactionSnapshot],
        categories: [FinanceCategorySnapshot],
        dayStatuses: [FinanceDayStatusSnapshot] = [],
        budgets: [FinanceBudgetSnapshot] = [],
        obligations: [FinanceObligationSnapshot] = [],
        savingsAccountIDs: Set<UUID> = [],
        incomePattern: IncomePattern = .variableDaily,
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> MonthlyFinancialSummary {
        let monthTxs = transactions.filter { month.contains($0.date, calendar: calendar) }
        let prevMonth = month.addingMonths(-1, calendar: calendar)
        let prevMonthTxs = transactions.filter { prevMonth.contains($0.date, calendar: calendar) }

        // الدخل المؤكد فقط يُحسب كأموال مستلمة فعلاً
        let confirmedIncomes = monthTxs.filter { $0.type == .income && $0.status == .confirmed }
        let expectedIncomes = monthTxs.filter { $0.type == .income && $0.status == .expected }
        let estimatedIncomes = monthTxs.filter { $0.type == .income && $0.status == .estimated }

        let confirmedIncome = confirmedIncomes.reduce(0) { $0 + $1.amount }
        let expectedIncome = expectedIncomes.reduce(0) { $0 + $1.amount }
        let estimatedIncome = estimatedIncomes.reduce(0) { $0 + $1.amount }

        let expenses = monthTxs.filter { $0.type == .expense }
        let totalExpenses = expenses.reduce(0) { $0 + $1.amount }

        let transfers = monthTxs.filter { $0.type == .transfer }
        let totalTransfers = transfers.reduce(0) { $0 + $1.amount }
        let savingsTransfers = transfers
            .filter { tx in
                if let target = tx.targetAccountID, savingsAccountIDs.contains(target) { return true }
                return tx.title.contains("ادخار") || tx.title.lowercased().contains("saving")
            }
            .reduce(0) { $0 + $1.amount }

        // الدخل الأسبوعي (آخر 7 أيام حتى now أو نهاية الشهر)
        let todayKey = DayKey(date: now, timeZone: calendar.timeZone)
        let weekStart = todayKey.adding(days: -6)
        let weeklyIncome = transactions
            .filter { tx in
                tx.type == .income && tx.status == .confirmed && (tx.day.map { $0 >= weekStart && $0 <= todayKey } ?? false)
            }
            .reduce(0) { $0 + $1.amount }

        // تجميع الدخل اليومي
        let incomeByDay = Dictionary(grouping: confirmedIncomes, by: \.dayKey)
        let statusByDay = Dictionary(dayStatuses.map { ($0.dayKey, $0.status) }, uniquingKeysWith: { _, latest in latest })
        let monthPrefix = month.id // "yyyy-MM"
        let allKnownDays = Set(incomeByDay.keys).union(statusByDay.keys.filter { $0.hasPrefix(monthPrefix) })

        var dailyBreakdowns: [DailyIncomeBreakdown] = []
        for dayKey in allKnownDays.sorted(by: >) {
            let dayTxs = incomeByDay[dayKey] ?? []
            let totalDay = dayTxs.reduce(0) { $0 + $1.amount }
            let explicitStatus: VariableDayStatusKind = totalDay > 0
                ? .earned
                : (statusByDay[dayKey] ?? .notRecorded)
            let primaryWork = dayTxs.first(where: { !$0.workType.isEmpty })?.workType
                ?? dayTxs.first?.title
                ?? explicitStatus.title
            let jobs = dayTxs.compactMap(\.jobsCount).reduce(0, +)
            let hours = dayTxs.compactMap(\.hoursWorked).reduce(0, +)

            dailyBreakdowns.append(
                DailyIncomeBreakdown(
                    dayKey: dayKey,
                    confirmedAmount: totalDay,
                    entryCount: dayTxs.count,
                    explicitStatus: explicitStatus,
                    primaryWorkType: primaryWork,
                    totalJobs: jobs,
                    totalHours: hours
                )
            )
        }

        let earningDays = dailyBreakdowns.filter { $0.confirmedAmount > 0 }
        let noWorkOrZeroDays = dailyBreakdowns.filter {
            $0.confirmedAmount == 0 && ($0.explicitStatus == .noWork || $0.explicitStatus == .noIncome)
        }.count

        let avgEarningDay = earningDays.isEmpty ? 0 : confirmedIncome / Double(earningDays.count)
        let calendarDaysCount: Int = {
            if month == FinanceMonthKey.from(date: now, calendar: calendar) {
                return max(1, calendar.component(.day, from: now))
            }
            return max(1, month.dayCount(calendar: calendar))
        }()
        let avgCalendarDay = confirmedIncome / Double(calendarDaysCount)

        let highestDay = earningDays.max(by: { $0.confirmedAmount < $1.confirmedAmount })
        let lowestDay = earningDays.min(by: { $0.confirmedAmount < $1.confirmedAmount })

        // الدخل حسب المصدر / نوع العمل
        let isEnglish = AppLanguage.current() == .english
        let groupedSources = Dictionary(grouping: confirmedIncomes) { tx -> String in
            let trimmedWork = tx.workType.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedWork.isEmpty { return trimmedWork }
            if let catID = tx.categoryID, let cat = categories.first(where: { $0.id == catID }) {
                return cat.displayName
            }
            return isEnglish ? "General Income" : "دخل عام"
        }
        let sourceSummaries = groupedSources.map { source, items in
            let sum = items.reduce(0) { $0 + $1.amount }
            let share = confirmedIncome > 0 ? (sum / confirmedIncome) * 100.0 : 0
            return SourceIncomeSummary(sourceName: source, totalAmount: sum, entryCount: items.count, sharePercent: share)
        }.sorted { $0.totalAmount > $1.totalAmount }

        // تصنيف المصروفات الشهري
        let uncategorizedCat = categories.first(where: \.isUncategorized)
        let groupedExpenses = Dictionary(grouping: expenses) { tx -> UUID? in
            tx.categoryID ?? uncategorizedCat?.id
        }
        var categorySummaries: [CategorySpendingSummary] = []
        var uncategorizedCount = 0

        for (catID, items) in groupedExpenses {
            let cat = catID.flatMap { id in categories.first(where: { $0.id == id }) }
            let isUncat = cat?.isUncategorized ?? (catID == nil)
            if isUncat { uncategorizedCount += items.count }

            let sum = items.reduce(0) { $0 + $1.amount }
            let largest = items.max(by: { $0.amount < $1.amount })
            let share = totalExpenses > 0 ? (sum / totalExpenses) * 100.0 : 0

            categorySummaries.append(
                CategorySpendingSummary(
                    categoryID: cat?.id ?? catID,
                    categoryName: cat?.displayName ?? (isEnglish ? "Uncategorized" : "غير مصنّف"),
                    icon: cat?.icon ?? "questionmark.circle",
                    colorName: cat?.colorName ?? "gray",
                    totalAmount: sum,
                    transactionCount: items.count,
                    largestExpenseAmount: largest?.amount ?? 0,
                    largestExpenseTitle: largest?.title ?? "",
                    sharePercent: share,
                    isUncategorized: isUncat
                )
            )
        }
        categorySummaries.sort { $0.totalAmount > $1.totalAmount }

        // أداء الميزانيات
        let budgetItems = budgets.filter(\.isEnabled).compactMap { budget -> BudgetPerformanceItem? in
            guard let cat = categories.first(where: { $0.id == budget.categoryID }) else { return nil }
            let spent = expenses.filter { $0.categoryID == budget.categoryID }.reduce(0) { $0 + $1.amount }
            return BudgetPerformanceItem(
                categoryID: budget.categoryID,
                categoryName: cat.displayName,
                monthlyLimit: budget.monthlyLimit,
                spentAmount: spent
            )
        }

        // الالتزامات المالية القادمة
        let pendingObligations = obligations.filter { !$0.isPaid }
        let obligationsTotal = pendingObligations.reduce(0) { $0 + $1.amount }

        // المقارنة مع الشهر السابق
        let prevIncome = prevMonthTxs
            .filter { $0.type == .income && $0.status == .confirmed }
            .reduce(0) { $0 + $1.amount }
        let prevExpenses = prevMonthTxs
            .filter { $0.type == .expense }
            .reduce(0) { $0 + $1.amount }

        let incomeChange = prevIncome > 0 ? ((confirmedIncome - prevIncome) / prevIncome) * 100.0 : nil
        let expenseChange = prevExpenses > 0 ? ((totalExpenses - prevExpenses) / prevExpenses) * 100.0 : nil

        // ميزانية متحفظة مبنية على الدخل الفعلي السابق والحالي (لأصحاب الدخل المتغير)
        let last3MonthsIncomes: [Double] = [0, -1, -2].compactMap { offset in
            let m = month.addingMonths(offset, calendar: calendar)
            let total = transactions
                .filter { $0.type == .income && $0.status == .confirmed && m.contains($0.date, calendar: calendar) }
                .reduce(0) { $0 + $1.amount }
            return total > 0 ? total : nil
        }
        let conservativeBase: Double = {
            if incomePattern == .fixedMonthly {
                return confirmedIncome > 0 ? confirmedIncome : (last3MonthsIncomes.first ?? 0)
            }
            if let minRecent = last3MonthsIncomes.min() {
                return minRecent * 0.85
            }
            return confirmedIncome * 0.85
        }()
        let emergencyTarget = max(totalExpenses, prevExpenses) * 3.0

        return MonthlyFinancialSummary(
            month: month,
            confirmedIncome: confirmedIncome,
            expectedIncome: expectedIncome,
            estimatedIncome: estimatedIncome,
            totalExpenses: totalExpenses,
            netCashFlow: confirmedIncome - totalExpenses,
            totalTransfers: totalTransfers,
            savingsTransfers: savingsTransfers,
            weeklyConfirmedIncome: weeklyIncome,
            earningDaysCount: earningDays.count,
            noWorkOrZeroDaysCount: noWorkOrZeroDays,
            averageOnEarningDays: avgEarningDay,
            averageAcrossCalendarDays: avgCalendarDay,
            highestEarningDay: highestDay,
            lowestEarningDay: lowestDay,
            dailyIncomeHistory: dailyBreakdowns,
            incomeBySource: sourceSummaries,
            expensesByCategory: categorySummaries,
            highestSpendingCategory: categorySummaries.first,
            uncategorizedCount: uncategorizedCount,
            budgetPerformance: budgetItems,
            upcomingObligationsTotal: obligationsTotal,
            upcomingObligationsCount: pendingObligations.count,
            previousMonthIncome: prevIncome,
            previousMonthExpenses: prevExpenses,
            incomeChangePercent: incomeChange,
            expenseChangePercent: expenseChange,
            conservativeMonthlyBudgetEstimate: conservativeBase,
            suggestedEmergencyReserveTarget: emergencyTarget
        )
    }

    static func compareMonths(
        first: FinanceMonthKey,
        second: FinanceMonthKey,
        transactions: [FinanceTransactionSnapshot],
        categories: [FinanceCategorySnapshot],
        dayStatuses: [FinanceDayStatusSnapshot] = [],
        budgets: [FinanceBudgetSnapshot] = [],
        obligations: [FinanceObligationSnapshot] = [],
        savingsAccountIDs: Set<UUID> = [],
        incomePattern: IncomePattern = .variableDaily,
        calendar: Calendar = .gregorian()
    ) -> FinanceMonthComparison {
        let s1 = summarizeMonth(
            first, transactions: transactions, categories: categories,
            dayStatuses: dayStatuses, budgets: budgets, obligations: obligations,
            savingsAccountIDs: savingsAccountIDs, incomePattern: incomePattern, calendar: calendar
        )
        let s2 = summarizeMonth(
            second, transactions: transactions, categories: categories,
            dayStatuses: dayStatuses, budgets: budgets, obligations: obligations,
            savingsAccountIDs: savingsAccountIDs, incomePattern: incomePattern, calendar: calendar
        )
        return FinanceMonthComparison(first: s1, second: s2)
    }

    /// توليد ملاحظات واقتراحات وصفية مبنية على البيانات الفعلية المسجلة فقط.
    static func generateInsights(
        summary: MonthlyFinancialSummary,
        transactions: [FinanceTransactionSnapshot],
        incomePattern: IncomePattern,
        isEnglish: Bool = AppLanguage.current() == .english
    ) -> [FinanceInsightItem] {
        var items: [FinanceInsightItem] = []

        // 1. مقارنة الدخل مع الشهر السابق
        if let pct = summary.incomeChangePercent, summary.previousMonthIncome > 0 {
            let rounded = Int(abs(pct).rounded())
            if pct >= 8 {
                items.append(FinanceInsightItem(
                    id: "income-up",
                    title: isEnglish ? "Higher income than last month" : "دخلك هذا الشهر أعلى من الشهر الماضي",
                    detail: isEnglish
                        ? "Confirmed income is up by \(rounded)% compared with last month."
                        : "ارتفع الدخل المؤكد بنسبة \(rounded)٪ مقارنة بالشهر السابق.",
                    systemImage: "arrow.up.right.circle.fill",
                    isWarning: false
                ))
            } else if pct <= -10 {
                items.append(FinanceInsightItem(
                    id: "income-down",
                    title: isEnglish ? "Lower income than last month" : "الدخل أقل من الشهر الماضي",
                    detail: isEnglish
                        ? "Confirmed income is \(rounded)% lower than last month so far."
                        : "الدخل المؤكد أقل بنسبة \(rounded)٪ مقارنة بالشهر الماضي حتى الآن.",
                    systemImage: "arrow.down.right.circle.fill",
                    isWarning: true
                ))
            }
        }

        // 2. أعلى فئة إنفاق
        if let top = summary.highestSpendingCategory, summary.totalExpenses > 0, top.sharePercent >= 25 {
            let pct = Int(top.sharePercent.rounded())
            items.append(FinanceInsightItem(
                id: "top-expense",
                title: isEnglish ? "\(top.categoryName) is your largest expense" : "«\(top.categoryName)» هي أعلى فئة إنفاق",
                detail: isEnglish
                    ? "It represents \(pct)% of your recorded expenses this month."
                    : "تمثّل \(pct)٪ من إجمالي مصروفاتك المسجلة هذا الشهر.",
                systemImage: "chart.pie.fill",
                isWarning: pct >= 45
            ))
        }

        // 3. تباين الدخل اليومي لأصحاب الدخل المتغير
        if incomePattern.emphasizesDailyTracking,
           let high = summary.highestEarningDay,
           let low = summary.lowestEarningDay,
           summary.earningDaysCount >= 3,
           high.confirmedAmount > low.confirmedAmount * 1.6 {
            items.append(FinanceInsightItem(
                id: "income-variance",
                title: isEnglish ? "Noticeable daily income variation" : "تفاوت واضح في الدخل اليومي",
                detail: isEnglish
                    ? "Earning days ranged from \(formattedAmount(low.confirmedAmount)) to \(formattedAmount(high.confirmedAmount))."
                    : "تراوح الدخل في أيام العمل بين \(formattedAmount(low.confirmedAmount)) و\(formattedAmount(high.confirmedAmount)).",
                systemImage: "waveform.path.ecg",
                isWarning: false
            ))
        }

        // 4. تحليل حجم العمل مقابل الدخل (فقط إذا سجل المستخدم عدد المهام في 3 أيام فأكثر)
        let workloadDays = summary.dailyIncomeHistory.filter { $0.confirmedAmount > 0 && $0.totalJobs > 0 }
        if workloadDays.count >= 3 {
            let avgJobs = Double(workloadDays.map(\.totalJobs).reduce(0, +)) / Double(workloadDays.count)
            let highJobDays = workloadDays.filter { Double($0.totalJobs) >= avgJobs }
            let lowJobDays = workloadDays.filter { Double($0.totalJobs) < avgJobs }
            if !highJobDays.isEmpty && !lowJobDays.isEmpty {
                let highAvg = highJobDays.map(\.confirmedAmount).reduce(0, +) / Double(highJobDays.count)
                let lowAvg = lowJobDays.map(\.confirmedAmount).reduce(0, +) / Double(lowJobDays.count)
                if highAvg > lowAvg * 1.15 {
                    items.append(FinanceInsightItem(
                        id: "workload-correlation",
                        title: isEnglish ? "Higher income on busier workdays" : "الدخل أعلى في الأيام ذات الأعمال الأكثر",
                        detail: isEnglish
                            ? "Your recorded income was higher on days when you completed more jobs."
                            : "كان دخلك أعلى في الأيام التي أنجزت فيها عدداً أكبر من الأعمال.",
                        systemImage: "briefcase.fill",
                        isWarning: false
                    ))
                }
            }
        }

        // 5. المعاملات غير المصنفة التي تحتاج مراجعة
        if summary.uncategorizedCount > 0 {
            items.append(FinanceInsightItem(
                id: "uncategorized-review",
                title: isEnglish ? "Uncategorized transactions to review" : "معاملات غير مصنّفة تحتاج مراجعة",
                detail: isEnglish
                    ? "You have \(summary.uncategorizedCount) transaction(s) in Uncategorized."
                    : "لديك \(summary.uncategorizedCount) معاملة في «غير مصنّف» يمكنك تصنيفها لتحسين الاقتراحات.",
                systemImage: "tray.full.fill",
                isWarning: true
            ))
        }

        return items
    }

    private static let formatterLock = NSLock()
    private static var cachedFormatters: [String: NumberFormatter] = [:]

    static func formattedAmount(_ value: Double, currencyCode: String? = nil) -> String {
        let code = currencyCode ?? (UserDefaults.standard.string(forKey: AppSettingsKeys.financeCurrencyCode) ?? "")
        let locale = AppLocale.current
        let fractionDigits = value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        let cacheKey = "\(locale.identifier)|\(fractionDigits)"

        formatterLock.lock()
        let formatter: NumberFormatter
        if let existing = cachedFormatters[cacheKey] {
            formatter = existing
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .decimal
            created.maximumFractionDigits = fractionDigits
            cachedFormatters[cacheKey] = created
            formatter = created
        }
        let numberText = formatter.string(from: NSNumber(value: value)) ?? "\(Int(value.rounded()))"
        formatterLock.unlock()

        return code.isEmpty ? numberText : "\(numberText) \(code)"
    }
}
