import Foundation

/// سعر صرف عملة بالنسبة للعملة الأساسية.
nonisolated struct CurrencyExchangeRate: Identifiable, Codable, Equatable, Sendable {
    var id: String { code }
    var code: String
    var nameAr: String
    /// قيمة الوحدة الواحدة من هذه العملة بالعملة الأساسية (مثلاً 1 USD = 3.75 SAR).
    var rateToBase: Double
}

/// توقّعات التدفق المالي: المؤكد + المتوقع + التقديري.
nonisolated struct FinanceForecastSnapshot: Equatable, Sendable {
    let confirmedIncome: Double
    let expectedIncome: Double
    let estimatedIncome: Double
    let confirmedExpenses: Double
    let expectedExpenses: Double

    var conservativeNet: Double { confirmedIncome - confirmedExpenses - expectedExpenses }
    var expectedNet: Double { (confirmedIncome + expectedIncome) - (confirmedExpenses + expectedExpenses) }
    var optimisticNet: Double { (confirmedIncome + expectedIncome + estimatedIncome) - (confirmedExpenses + expectedExpenses) }
}

/// توسعات المالية: ربط أهداف الادخار بالأهداف الرئيسية، التوقعات الثلاثية، وتحويل العملات (المرحلة 9).
nonisolated enum FinanceExpansionEngine {
    static let goalLinksKey = "personalos.finance.savings_goal_links.v1"
    static let currencyRatesKey = "personalos.finance.currency_rates.v1"

    // MARK: - Savings Goal <-> Main Goal Links

    static func loadGoalLinks(defaults: UserDefaults = .standard) -> [String: String] {
        guard let data = defaults.data(forKey: goalLinksKey),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func linkSavingsGoal(_ savingsGoalID: UUID, toMainGoal mainGoalID: UUID?, defaults: UserDefaults = .standard) {
        var map = loadGoalLinks(defaults: defaults)
        if let mainGoalID {
            map[savingsGoalID.uuidString] = mainGoalID.uuidString
        } else {
            map.removeValue(forKey: savingsGoalID.uuidString)
        }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: goalLinksKey)
        }
    }

    static func linkedMainGoalID(forSavingsGoal savingsGoalID: UUID, defaults: UserDefaults = .standard) -> UUID? {
        guard let raw = loadGoalLinks(defaults: defaults)[savingsGoalID.uuidString] else { return nil }
        return UUID(uuidString: raw)
    }

    static func savingsGoalIDs(forMainGoal mainGoalID: UUID, defaults: UserDefaults = .standard) -> [UUID] {
        let target = mainGoalID.uuidString
        return loadGoalLinks(defaults: defaults)
            .filter { $0.value == target }
            .compactMap { UUID(uuidString: $0.key) }
    }

    static func unlinkMainGoal(id mainGoalID: UUID, defaults: UserDefaults = .standard) {
        let target = mainGoalID.uuidString
        var map = loadGoalLinks(defaults: defaults)
        let keysToRemove = map.filter { $0.value == target }.map(\.key)
        guard !keysToRemove.isEmpty else { return }
        for key in keysToRemove { map.removeValue(forKey: key) }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: goalLinksKey)
        }
    }

    // MARK: - Confirmed / Expected / Estimated Forecast

    static func forecast(from summary: MonthlyFinancialSummary) -> FinanceForecastSnapshot {
        FinanceForecastSnapshot(
            confirmedIncome: summary.confirmedIncome,
            expectedIncome: summary.expectedIncome,
            estimatedIncome: summary.estimatedIncome,
            confirmedExpenses: summary.totalExpenses,
            expectedExpenses: summary.expectedExpenses
        )
    }

    // MARK: - Multi-Currency Conversion

    static let defaultRates: [CurrencyExchangeRate] = [
        CurrencyExchangeRate(code: "SAR", nameAr: "ريال سعودي", rateToBase: 1.0),
        CurrencyExchangeRate(code: "USD", nameAr: "دولار أمريكي", rateToBase: 3.75),
        CurrencyExchangeRate(code: "AED", nameAr: "درهم إماراتي", rateToBase: 1.02),
        CurrencyExchangeRate(code: "EUR", nameAr: "يورو", rateToBase: 4.05),
        CurrencyExchangeRate(code: "YER", nameAr: "ريال يمني", rateToBase: 0.007)
    ]

    static func loadRates(defaults: UserDefaults = .standard) -> [CurrencyExchangeRate] {
        guard let data = defaults.data(forKey: currencyRatesKey),
              let decoded = try? JSONDecoder().decode([CurrencyExchangeRate].self, from: data),
              !decoded.isEmpty else {
            return defaultRates
        }
        return decoded
    }

    static func saveRates(_ rates: [CurrencyExchangeRate], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(rates) {
            defaults.set(data, forKey: currencyRatesKey)
        }
    }

    static func convert(
        amount: Double,
        from fromCode: String,
        to toCode: String,
        rates: [CurrencyExchangeRate]? = nil,
        defaults: UserDefaults = .standard
    ) -> Double? {
        let resolvedRates = rates ?? loadRates(defaults: defaults)
        guard let fromRate = resolvedRates.first(where: { $0.code.caseInsensitiveCompare(fromCode) == .orderedSame })?.rateToBase,
              let toRate = resolvedRates.first(where: { $0.code.caseInsensitiveCompare(toCode) == .orderedSame })?.rateToBase,
              fromRate > 0, toRate > 0 else {
            return nil
        }
        let inBase = amount * fromRate
        return inBase / toRate
    }
}
