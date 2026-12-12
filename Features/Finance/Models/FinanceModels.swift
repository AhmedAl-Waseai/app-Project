import Foundation
import SwiftData

/// نمط الدخل الخاص بالمستخدم — يدعم الدخل المتغير واليومي والمختلط دون افتراض راتب ثابت.
nonisolated enum IncomePattern: String, Codable, CaseIterable, Identifiable, Sendable {
    case fixedMonthly
    case daily
    case variableDaily
    case weekly
    case hourly
    case perJob
    case commission
    case multipleSources
    case mixed

    var id: String { rawValue }

    var isEnglish: Bool { AppLanguage.current() == .english }

    var title: String {
        switch self {
        case .fixedMonthly:    return isEnglish ? "Fixed Monthly Salary" : "راتب شهري ثابت"
        case .daily:           return isEnglish ? "Daily Income" : "دخل يومي"
        case .variableDaily:   return isEnglish ? "Variable Daily Income" : "دخل يومي متغير"
        case .weekly:          return isEnglish ? "Weekly Income" : "دخل أسبوعي"
        case .hourly:          return isEnglish ? "Hourly Income" : "دخل بالساعة"
        case .perJob:          return isEnglish ? "Per-Job / Project" : "بالعمل أو المشروع"
        case .commission:      return isEnglish ? "Commission-Based" : "بالعمولة"
        case .multipleSources: return isEnglish ? "Multiple Income Sources" : "مصادر دخل متعددة"
        case .mixed:           return isEnglish ? "Mixed (Salary + Daily/Freelance)" : "مختلط (راتب + يومي/حر)"
        }
    }

    var subtitle: String {
        switch self {
        case .fixedMonthly:    return isEnglish ? "Consistent monthly paycheck" : "دخل شهري منتظم"
        case .daily:           return isEnglish ? "Regular daily earnings" : "أرباح يومية منتظمة"
        case .variableDaily:   return isEnglish ? "Changes by customers, sales, or workload" : "يتغير حسب العملاء أو المبيعات أو حجم العمل"
        case .weekly:          return isEnglish ? "Paid weekly" : "استلام أسبوعي"
        case .hourly:          return isEnglish ? "Calculated by hours worked" : "يُحسب بعدد ساعات العمل"
        case .perJob:          return isEnglish ? "Earned per completed task or project" : "لكل مهمة أو مشروع منجز"
        case .commission:      return isEnglish ? "Percentage of sales or deals" : "نسبة من المبيعات أو الصفقات"
        case .multipleSources: return isEnglish ? "Several independent income streams" : "عدة مصادر دخل مستقلة"
        case .mixed:           return isEnglish ? "Base salary plus variable side income" : "راتب أساسي مع دخل يومي أو حر إضافي"
        }
    }

    var systemImage: String {
        switch self {
        case .fixedMonthly:    return "calendar.badge.clock"
        case .daily:           return "sun.max.fill"
        case .variableDaily:   return "waveform.path.ecg"
        case .weekly:          return "calendar"
        case .hourly:          return "clock.fill"
        case .perJob:          return "briefcase.fill"
        case .commission:      return "percent"
        case .multipleSources: return "square.stack.3d.up.fill"
        case .mixed:           return "arrow.triangle.branch"
        }
    }

    var emphasizesDailyTracking: Bool {
        switch self {
        case .daily, .variableDaily, .hourly, .perJob, .commission, .multipleSources, .mixed:
            return true
        case .fixedMonthly, .weekly:
            return false
        }
    }
}

/// نوع المعاملة المالية: دخل، مصروف، أو تحويل بين حسابات المستخدم (لا يُحسب التحويل دخلاً ولا مصروفاً).
nonisolated enum FinanceTransactionType: String, Codable, CaseIterable, Identifiable, Sendable {
    case income
    case expense
    case transfer

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .income:   return isEnglish ? "Income" : "دخل"
        case .expense:  return isEnglish ? "Expense" : "مصروف"
        case .transfer: return isEnglish ? "Transfer" : "تحويل"
        }
    }

    var systemImage: String {
        switch self {
        case .income:   return "arrow.down.left.circle.fill"
        case .expense:  return "arrow.up.right.circle.fill"
        case .transfer: return "arrow.left.arrow.right.circle.fill"
        }
    }
}

/// حالة تحقق الدخل: مؤكد (مستلم فعلاً)، متوقع، أو تقديري.
/// لا يُحسب الدخل المتوقع أو التقديري كأموال مستلمة فعلاً.
nonisolated enum FinanceConfirmationStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case confirmed
    case expected
    case estimated

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .confirmed: return isEnglish ? "Confirmed" : "مؤكد"
        case .expected:  return isEnglish ? "Expected" : "متوقع"
        case .estimated: return isEnglish ? "Estimated" : "تقديري"
        }
    }
}

/// حالة اليوم الصريحة لأصحاب الدخل المتغير (حتى لا يُعد يوم بلا دخل سجلاً مفقوداً تلقائياً).
nonisolated enum VariableDayStatusKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case earned
    case noWork
    case noIncome
    case notRecorded

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .earned:      return isEnglish ? "Earned" : "يوم بدخل"
        case .noWork:      return isEnglish ? "No Work" : "بدون عمل"
        case .noIncome:    return isEnglish ? "Worked, No Income" : "عمل بلا دخل"
        case .notRecorded: return isEnglish ? "Not Recorded" : "غير مسجّل"
        }
    }

    var systemImage: String {
        switch self {
        case .earned:      return "checkmark.circle.fill"
        case .noWork:      return "moon.zzz.fill"
        case .noIncome:    return "minus.circle.fill"
        case .notRecorded: return "questionmark.circle"
        }
    }
}

/// نوع حساب المستخدم الشخصي.
nonisolated enum FinanceAccountKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case cash
    case bank
    case wallet
    case savings

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .cash:    return isEnglish ? "Cash" : "نقدي"
        case .bank:    return isEnglish ? "Bank" : "بنك"
        case .wallet:  return isEnglish ? "Digital Wallet" : "محفظة إلكترونية"
        case .savings: return isEnglish ? "Savings" : "ادخار"
        }
    }

    var systemImage: String {
        switch self {
        case .cash:    return "banknote.fill"
        case .bank:    return "building.columns.fill"
        case .wallet:  return "wallet.bifold.fill"
        case .savings: return "lock.shield.fill"
        }
    }
}

/// حساب مالي شخصي (نقدي، بنكي، محفظة، أو ادخار).
@Model
final class FinanceAccount {
    var id: UUID = UUID()
    var name: String = ""
    var kindRaw: String = FinanceAccountKind.cash.rawValue
    var initialBalance: Double = 0
    var isArchived: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date.now

    init(
        id: UUID = UUID(),
        name: String,
        kind: FinanceAccountKind = .cash,
        initialBalance: Double = 0,
        isArchived: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.kindRaw = kind.rawValue
        self.initialBalance = initialBalance
        self.isArchived = isArchived
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    var kind: FinanceAccountKind {
        get { FinanceAccountKind(rawValue: kindRaw) ?? .cash }
        set { kindRaw = newValue.rawValue }
    }
}

/// تصنيف مالي (مصروف أو دخل) يدعم التصنيفات الافتراضية والمخصصة والتصنيفات الفرعية.
@Model
final class FinanceCategory {
    var id: UUID = UUID()
    var key: String = ""
    var nameAr: String = ""
    var nameEn: String = ""
    var kindRaw: String = FinanceTransactionType.expense.rawValue
    var icon: String = "tag.fill"
    var colorName: String = "indigo"
    var parentCategoryID: UUID? = nil
    var keywordsRaw: String = ""
    var isSystem: Bool = false
    var isUncategorized: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date.now

    init(
        id: UUID = UUID(),
        key: String,
        nameAr: String,
        nameEn: String,
        kind: FinanceTransactionType = .expense,
        icon: String = "tag.fill",
        colorName: String = "indigo",
        parentCategoryID: UUID? = nil,
        keywords: [String] = [],
        isSystem: Bool = false,
        isUncategorized: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = .now
    ) {
        self.id = id
        self.key = key
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.kindRaw = kind.rawValue
        self.icon = icon
        self.colorName = colorName
        self.parentCategoryID = parentCategoryID
        self.keywordsRaw = keywords.joined(separator: "|")
        self.isSystem = isSystem
        self.isUncategorized = isUncategorized
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    var kind: FinanceTransactionType {
        get { FinanceTransactionType(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    var displayName: String {
        AppLanguage.current() == .english
            ? (nameEn.isEmpty ? nameAr : nameEn)
            : (nameAr.isEmpty ? nameEn : nameAr)
    }

    var keywords: [String] {
        get {
            keywordsRaw
                .split(separator: "|")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        set {
            keywordsRaw = newValue.joined(separator: "|")
        }
    }
}

/// معاملة مالية واحدة (دخل مؤكد/متوقع/تقديري، مصروف، أو تحويل بين الحسابات).
@Model
final class FinanceTransaction {
    var id: UUID = UUID()
    var typeRaw: String = FinanceTransactionType.expense.rawValue
    var statusRaw: String = FinanceConfirmationStatus.confirmed.rawValue
    var amount: Double = 0
    var date: Date = Date.now
    var dayKey: String = ""
    var title: String = ""
    var notes: String = ""
    var categoryID: UUID? = nil
    var subcategoryName: String = ""
    var accountID: UUID? = nil
    /// للتحويلات بين حسابات المستخدم فقط.
    var targetAccountID: UUID? = nil
    /// نوع العمل أو مصدر الدخل (مثلاً: عمل حر، مبيعات، عميل، راتب).
    var workType: String = ""
    /// عدد المهام أو الأعمال المنجزة في هذا الدخل (اختياري).
    var jobsCount: Int? = nil
    /// ساعات العمل المسجلة (اختياري).
    var hoursWorked: Double? = nil
    var wasAutoCategorized: Bool = false
    /// F4: معرّف قاعدة التكرار التي ولّدت هذه المعاملة (اختياري).
    var recurringRuleID: UUID? = nil
    /// F4: مفتاح توليد فريد (ruleID|dayKey) لمنع التكرار.
    var generatedKey: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(
        id: UUID = UUID(),
        type: FinanceTransactionType,
        status: FinanceConfirmationStatus = .confirmed,
        amount: Double,
        date: Date = .now,
        dayKey: String? = nil,
        title: String,
        notes: String = "",
        categoryID: UUID? = nil,
        subcategoryName: String = "",
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        workType: String = "",
        jobsCount: Int? = nil,
        hoursWorked: Double? = nil,
        wasAutoCategorized: Bool = false,
        recurringRuleID: UUID? = nil,
        generatedKey: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.typeRaw = type.rawValue
        self.statusRaw = status.rawValue
        self.amount = max(0, amount)
        self.date = date
        self.dayKey = dayKey ?? DayKey(date: date, timeZone: Calendar.gregorian().timeZone).rawValue
        self.title = title
        self.notes = notes
        self.categoryID = categoryID
        self.subcategoryName = subcategoryName
        self.accountID = accountID
        self.targetAccountID = targetAccountID
        self.workType = workType
        self.jobsCount = jobsCount
        self.hoursWorked = hoursWorked
        self.wasAutoCategorized = wasAutoCategorized
        self.recurringRuleID = recurringRuleID
        self.generatedKey = generatedKey
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var type: FinanceTransactionType {
        get { FinanceTransactionType(rawValue: typeRaw) ?? .expense }
        set { typeRaw = newValue.rawValue }
    }

    var status: FinanceConfirmationStatus {
        get { FinanceConfirmationStatus(rawValue: statusRaw) ?? .confirmed }
        set { statusRaw = newValue.rawValue }
    }

    var day: DayKey? {
        DayKey(rawValue: dayKey)
    }
}

/// سجل حالة يوم لدخل متغير (بدون عمل / عمل بلا دخل / غير مسجل).
@Model
final class FinanceDayStatus {
    var id: UUID = UUID()
    var dayKey: String = ""
    var statusRaw: String = VariableDayStatusKind.noWork.rawValue
    var notes: String = ""
    var updatedAt: Date = Date.now

    init(
        id: UUID = UUID(),
        dayKey: String,
        status: VariableDayStatusKind,
        notes: String = "",
        updatedAt: Date = .now
    ) {
        self.id = id
        self.dayKey = dayKey
        self.statusRaw = status.rawValue
        self.notes = notes
        self.updatedAt = updatedAt
    }

    var status: VariableDayStatusKind {
        get { VariableDayStatusKind(rawValue: statusRaw) ?? .noWork }
        set { statusRaw = newValue.rawValue }
    }
}

/// قاعدة تصنيف شخصية يتعلمها النظام محلياً عند تأكيد أو تعديل المستخدم لتصنيف مقترح.
@Model
final class FinanceCategorizationRule {
    var id: UUID = UUID()
    var normalizedKeyword: String = ""
    var categoryID: UUID = UUID()
    var transactionTypeRaw: String = FinanceTransactionType.expense.rawValue
    var hitCount: Int = 1
    var updatedAt: Date = Date.now

    init(
        id: UUID = UUID(),
        normalizedKeyword: String,
        categoryID: UUID,
        transactionType: FinanceTransactionType,
        hitCount: Int = 1,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.normalizedKeyword = normalizedKeyword
        self.categoryID = categoryID
        self.transactionTypeRaw = transactionType.rawValue
        self.hitCount = hitCount
        self.updatedAt = updatedAt
    }

    var transactionType: FinanceTransactionType {
        get { FinanceTransactionType(rawValue: transactionTypeRaw) ?? .expense }
        set { transactionTypeRaw = newValue.rawValue }
    }
}

/// ميزانية اختيارية لتصنيف معين (لا تفترض راتباً ثابتاً).
@Model
final class FinanceBudget {
    var id: UUID = UUID()
    var categoryID: UUID = UUID()
    var monthlyLimit: Double = 0
    var isEnabled: Bool = true
    var updatedAt: Date = Date.now

    init(
        id: UUID = UUID(),
        categoryID: UUID,
        monthlyLimit: Double,
        isEnabled: Bool = true,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.categoryID = categoryID
        self.monthlyLimit = max(0, monthlyLimit)
        self.isEnabled = isEnabled
        self.updatedAt = updatedAt
    }
}

/// تكرار الالتزام. لا يولّد التالي إلا عند الدفع.
nonisolated enum FinanceObligationRecurrence: String, CaseIterable, Identifiable, Sendable {
    case none
    case weekly
    case monthly
    case yearly

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .none:    return isEnglish ? "One time" : "مرة واحدة"
        case .weekly:  return isEnglish ? "Weekly" : "أسبوعي"
        case .monthly: return isEnglish ? "Monthly" : "شهري"
        case .yearly:  return isEnglish ? "Yearly" : "سنوي"
        }
    }

    var systemImage: String {
        switch self {
        case .none: return "minus"
        case .weekly: return "arrow.clockwise"
        case .monthly: return "calendar"
        case .yearly: return "calendar.badge.clock"
        }
    }

    /// أول موعد بعد `dueDate`، مع الحفاظ على يوم الشهر الأصلي وقصّه لنهاية الشهر.
    /// أمثلة: 31 يناير ← 28 فبراير (أو 29 في الكبيسة) ← 31 مارس.
    func nextDueDate(
        after dueDate: Date,
        anchorDay: Int,
        calendar: Calendar
    ) -> Date? {
        switch self {
        case .none:
            return nil
        case .weekly:
            return calendar.date(byAdding: .day, value: 7, to: dueDate)
        case .monthly:
            let components = calendar.dateComponents([.year, .month, .hour, .minute, .second], from: dueDate)
            guard let year = components.year, let month = components.month else { return nil }
            let moved = DateComponents(year: year, month: month + 1, day: 1)
            guard let monthStart = calendar.date(from: moved),
                  let dayRange = calendar.range(of: .day, in: .month, for: monthStart) else {
                return nil
            }
            let day = min(max(anchorDay, 1), dayRange.count)
            return calendar.date(from: DateComponents(
                year: year,
                month: month + 1,
                day: day,
                hour: components.hour,
                minute: components.minute,
                second: components.second
            ))
        case .yearly:
            let components = calendar.dateComponents([.year, .month, .hour, .minute, .second], from: dueDate)
            guard let year = components.year, let month = components.month else { return nil }
            let targetYear = year + 1
            let probe = calendar.date(from: DateComponents(year: targetYear, month: month, day: 1))
            guard let probe, let dayRange = calendar.range(of: .day, in: .month, for: probe) else {
                return nil
            }
            let day = min(max(anchorDay, 1), dayRange.count)
            return calendar.date(from: DateComponents(
                year: targetYear,
                month: month,
                day: day,
                hour: components.hour,
                minute: components.minute,
                second: components.second
            ))
        }
    }
}

/// التزام مالي قادم (إيجار، اشتراك، فاتورة، قسط) يُعرض في الملخص الشهري.
@Model
final class FinanceObligation {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    var dueDate: Date = Date.now
    var categoryID: UUID? = nil
    var isPaid: Bool = false
    var createdAt: Date = Date.now

    /// F3: المعاملة التي أنشأها الدفع (اختياري؛ الالتزامات القديمة المدفوعة بلا معاملة).
    var paidTransactionID: UUID? = nil
    /// F3: حساب الدفع المفضّل.
    var accountID: UUID? = nil
    /// F3: none / weekly / monthly / yearly.
    var recurrenceRaw: String = FinanceObligationRecurrence.none.rawValue
    /// F3: يوم الشهر الأصلي لمنع انجراف 31 → 28 → 28.
    var recurrenceAnchorDay: Int = 0
    /// F3: الالتزام المصدر الذي ولّد هذا الالتزام.
    var generatedFromID: UUID? = nil

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        dueDate: Date = .now,
        categoryID: UUID? = nil,
        isPaid: Bool = false,
        createdAt: Date = .now,
        paidTransactionID: UUID? = nil,
        accountID: UUID? = nil,
        recurrence: FinanceObligationRecurrence = .none,
        recurrenceAnchorDay: Int = 0,
        generatedFromID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.amount = max(0, amount)
        self.dueDate = dueDate
        self.categoryID = categoryID
        self.isPaid = isPaid
        self.createdAt = createdAt
        self.paidTransactionID = paidTransactionID
        self.accountID = accountID
        self.recurrenceRaw = recurrence.rawValue
        self.recurrenceAnchorDay = recurrenceAnchorDay
        self.generatedFromID = generatedFromID
    }

    var recurrence: FinanceObligationRecurrence {
        get { FinanceObligationRecurrence(rawValue: recurrenceRaw) ?? .none }
        set { recurrenceRaw = newValue.rawValue }
    }
}

// MARK: - F4: المعاملات المتكررة

/// تكرار قاعدة المعاملة المتكررة.
nonisolated enum FinanceRecurringFrequency: String, Codable, CaseIterable, Identifiable, Sendable {
    case daily
    case weekly
    case monthly
    case yearly

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .daily:   return isEnglish ? "Daily" : "يومي"
        case .weekly:  return isEnglish ? "Weekly" : "أسبوعي"
        case .monthly: return isEnglish ? "Monthly" : "شهري"
        case .yearly:  return isEnglish ? "Yearly" : "سنوي"
        }
    }

    var systemImage: String {
        switch self {
        case .daily:   return "sun.max"
        case .weekly:  return "arrow.clockwise"
        case .monthly: return "calendar"
        case .yearly:  return "calendar.badge.clock"
        }
    }

    /// يحسب الموعد التالي بعد `date` مع الحفاظ على `anchorDay` لمنع انجراف نهاية الشهر.
    func nextOccurrence(after date: Date, anchorDay: Int, calendar: Calendar) -> Date? {
        switch self {
        case .daily:
            return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly:
            return calendar.date(byAdding: .day, value: 7, to: date)
        case .monthly:
            let components = calendar.dateComponents([.year, .month, .hour, .minute, .second], from: date)
            guard let year = components.year, let month = components.month else { return nil }
            let probe = DateComponents(year: year, month: month + 1, day: 1)
            guard let monthStart = calendar.date(from: probe),
                  let dayRange = calendar.range(of: .day, in: .month, for: monthStart) else {
                return nil
            }
            let day = min(max(anchorDay, 1), dayRange.count)
            return calendar.date(from: DateComponents(
                year: year,
                month: month + 1,
                day: day,
                hour: components.hour,
                minute: components.minute,
                second: components.second
            ))
        case .yearly:
            let components = calendar.dateComponents([.year, .month, .hour, .minute, .second], from: date)
            guard let year = components.year, let month = components.month else { return nil }
            let targetYear = year + 1
            guard let probe = calendar.date(from: DateComponents(year: targetYear, month: month, day: 1)),
                  let dayRange = calendar.range(of: .day, in: .month, for: probe) else {
                return nil
            }
            let day = min(max(anchorDay, 1), dayRange.count)
            return calendar.date(from: DateComponents(
                year: targetYear,
                month: month,
                day: day,
                hour: components.hour,
                minute: components.minute,
                second: components.second
            ))
        }
    }
}

/// قاعدة معاملة متكررة (دخل، مصروف، أو تحويل) تولّد معاملات عند الاستحقاق بشكل غير مكرر.
@Model
final class FinanceRecurringRule {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    var typeRaw: String = FinanceTransactionType.expense.rawValue
    var categoryID: UUID? = nil
    var accountID: UUID? = nil
    var targetAccountID: UUID? = nil
    var frequencyRaw: String = FinanceRecurringFrequency.monthly.rawValue
    var anchorDay: Int = 1
    var startDate: Date = Date.now
    var endDate: Date? = nil
    var lastGeneratedDayKey: String = ""
    var requiresConfirmation: Bool = false
    var isEnabled: Bool = true
    var createdAt: Date = Date.now

    init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        type: FinanceTransactionType = .expense,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        frequency: FinanceRecurringFrequency = .monthly,
        anchorDay: Int = 1,
        startDate: Date = .now,
        endDate: Date? = nil,
        lastGeneratedDayKey: String = "",
        requiresConfirmation: Bool = false,
        isEnabled: Bool = true,
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.amount = max(0, amount)
        self.typeRaw = type.rawValue
        self.categoryID = categoryID
        self.accountID = accountID
        self.targetAccountID = targetAccountID
        self.frequencyRaw = frequency.rawValue
        self.anchorDay = min(max(anchorDay, 1), 31)
        self.startDate = startDate
        self.endDate = endDate
        self.lastGeneratedDayKey = lastGeneratedDayKey
        self.requiresConfirmation = requiresConfirmation
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }

    var type: FinanceTransactionType {
        get { FinanceTransactionType(rawValue: typeRaw) ?? .expense }
        set { typeRaw = newValue.rawValue }
    }

    var frequency: FinanceRecurringFrequency {
        get { FinanceRecurringFrequency(rawValue: frequencyRaw) ?? .monthly }
        set { frequencyRaw = newValue.rawValue }
    }
}

// MARK: - F5: الديون والسلف

/// اتجاه الدين: لي عند الناس أم عليّ للناس.
nonisolated enum FinanceDebtDirection: String, Codable, CaseIterable, Identifiable, Sendable {
    case owedToMe
    case iOwe

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .owedToMe: return isEnglish ? "Owed to Me" : "لي عند الناس"
        case .iOwe:     return isEnglish ? "I Owe" : "عليّ للناس"
        }
    }

    var systemImage: String {
        switch self {
        case .owedToMe: return "arrow.down.left.circle.fill"
        case .iOwe:     return "arrow.up.right.circle.fill"
        }
    }
}

/// سجل دين أو سلفة مرتبط بشخص معين.
@Model
final class FinanceDebt {
    var id: UUID = UUID()
    var personName: String = ""
    var directionRaw: String = FinanceDebtDirection.owedToMe.rawValue
    var principal: Double = 0
    var dueDate: Date? = nil
    var notes: String = ""
    var isSettled: Bool = false
    var createdAt: Date = Date.now

    init(
        id: UUID = UUID(),
        personName: String,
        direction: FinanceDebtDirection = .owedToMe,
        principal: Double,
        dueDate: Date? = nil,
        notes: String = "",
        isSettled: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.personName = personName
        self.directionRaw = direction.rawValue
        self.principal = max(0, principal)
        self.dueDate = dueDate
        self.notes = notes
        self.isSettled = isSettled
        self.createdAt = createdAt
    }

    var direction: FinanceDebtDirection {
        get { FinanceDebtDirection(rawValue: directionRaw) ?? .owedToMe }
        set { directionRaw = newValue.rawValue }
    }
}

/// دفعة سداد جزئية أو كاملة على دين.
@Model
final class FinanceDebtPayment {
    var id: UUID = UUID()
    var debtID: UUID = UUID()
    var amount: Double = 0
    var date: Date = Date.now
    var accountID: UUID? = nil
    var transactionID: UUID? = nil
    var notes: String = ""

    init(
        id: UUID = UUID(),
        debtID: UUID,
        amount: Double,
        date: Date = .now,
        accountID: UUID? = nil,
        transactionID: UUID? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.debtID = debtID
        self.amount = max(0, amount)
        self.date = date
        self.accountID = accountID
        self.transactionID = transactionID
        self.notes = notes
    }
}

// MARK: - F6: أهداف الادخار

/// هدف ادخار مالي (مربوط بحساب ادخار أو متتبع يدوياً، بلا ربط بالنقاط).
@Model
final class FinanceSavingsGoal {
    var id: UUID = UUID()
    var title: String = ""
    var targetAmount: Double = 0
    var targetDate: Date? = nil
    var linkedAccountID: UUID? = nil
    var manualSaved: Double = 0
    var createdAt: Date = Date.now
    var isCompleted: Bool = false

    init(
        id: UUID = UUID(),
        title: String,
        targetAmount: Double,
        targetDate: Date? = nil,
        linkedAccountID: UUID? = nil,
        manualSaved: Double = 0,
        createdAt: Date = .now,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.title = title
        self.targetAmount = max(0, targetAmount)
        self.targetDate = targetDate
        self.linkedAccountID = linkedAccountID
        self.manualSaved = max(0, manualSaved)
        self.createdAt = createdAt
        self.isCompleted = isCompleted
    }
}

