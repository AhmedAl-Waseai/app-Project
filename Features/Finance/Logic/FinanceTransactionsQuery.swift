import Foundation
import SwiftData

/// نطاق الفترة الزمنية المتاح في شاشة كل المعاملات (لا يُحفظ بين الجلسات).
enum FinanceTransactionsDateRange: String, CaseIterable, Identifiable, Sendable {
    case thisMonth
    case lastMonth
    case lastThreeMonths
    case thisYear
    case custom

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .thisMonth:       return isEnglish ? "This Month" : "هذا الشهر"
        case .lastMonth:       return isEnglish ? "Last Month" : "الشهر الماضي"
        case .lastThreeMonths: return isEnglish ? "Last 3 Months" : "آخر 3 أشهر"
        case .thisYear:        return isEnglish ? "This Year" : "هذه السنة"
        case .custom:          return isEnglish ? "Custom Range" : "نطاق مخصص"
        }
    }

    /// نطاق نصف مفتوح `[البداية، النهاية)` حتى لا تتكرر معاملة عند حدود اليوم.
    func interval(
        now: Date,
        calendar: Calendar,
        customStart: Date = .now,
        customEnd: Date = .now
    ) -> DateInterval {
        let currentMonthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        switch self {
        case .thisMonth:
            let end = calendar.date(byAdding: .month, value: 1, to: currentMonthStart) ?? now
            return DateInterval(start: currentMonthStart, end: end)

        case .lastMonth:
            let start = calendar.date(byAdding: .month, value: -1, to: currentMonthStart) ?? now
            return DateInterval(start: start, end: currentMonthStart)

        case .lastThreeMonths:
            let start = calendar.date(byAdding: .month, value: -2, to: currentMonthStart) ?? now
            let end = calendar.date(byAdding: .month, value: 1, to: currentMonthStart) ?? now
            return DateInterval(start: start, end: end)

        case .thisYear:
            let start = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
            let end = calendar.date(byAdding: .year, value: 1, to: start) ?? now
            return DateInterval(start: start, end: end)

        case .custom:
            var start = calendar.startOfDay(for: customStart)
            var end = calendar.startOfDay(for: customEnd)
            if end < start { swap(&start, &end) }
            guard let exclusiveEnd = calendar.date(byAdding: .day, value: 1, to: end) else {
                return DateInterval(start: start, end: end)
            }
            return DateInterval(start: start, end: exclusiveEnd)
        }
    }
}

/// فلتر شاشة كل المعاملات. قيمة بسيطة غير محفوظة بين الجلسات.
struct FinanceTransactionsFilter: Equatable {
    var dateRange: FinanceTransactionsDateRange = .thisMonth
    var customStart: Date
    var customEnd: Date
    var accountID: UUID?
    var categoryIDs: Set<UUID> = []
    var types: Set<FinanceTransactionType> = []
    var statuses: Set<FinanceConfirmationStatus> = []
    var searchText: String = ""

    init(now: Date = .now, calendar: Calendar = .gregorian()) {
        let interval = FinanceTransactionsDateRange.thisMonth.interval(now: now, calendar: calendar)
        self.customStart = interval.start
        self.customEnd = now
    }

    func resolvedInterval(now: Date = .now, calendar: Calendar = .gregorian()) -> DateInterval {
        dateRange.interval(
            now: now,
            calendar: calendar,
            customStart: customStart,
            customEnd: customEnd
        )
    }

    /// عدد الفلاتر المفعّلة، تُستخدم شارة زر الفلاتر وقائمة الـ chips.
    var activeFilterCount: Int {
        var count = 0
        if dateRange != .thisMonth { count += 1 }
        if accountID != nil { count += 1 }
        count += categoryIDs.count
        count += types.count
        count += statuses.count
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        return count
    }
}

/// صفحة من المعاملات مع موضع المتابعة في الجدول الأصلي.
struct FinanceTransactionsPage {
    let items: [FinanceTransaction]
    let nextOffset: Int
    let isExhausted: Bool
}

/// ملخص نتيجة الفلتر بالكامل (وليس الصفحة المحمّلة فقط).
struct FinanceTransactionsResultSummary: Equatable {
    var confirmedIncome: Double = 0
    var confirmedExpense: Double = 0
    var expectedIncome: Double = 0
    var expectedExpense: Double = 0
    var estimatedIncome: Double = 0
    var estimatedExpense: Double = 0
    var totalCount: Int = 0
    var transferCount: Int = 0
    var confirmedTransferCount: Int = 0

    var netConfirmed: Double { confirmedIncome - confirmedExpense }
    var totalExpectedIncome: Double { expectedIncome + estimatedIncome }
    var totalExpectedExpense: Double { expectedExpense + estimatedExpense }

    mutating func add(_ transaction: FinanceTransaction) {
        totalCount += 1
        switch transaction.type {
        case .transfer:
            transferCount += 1
            if transaction.status == .confirmed { confirmedTransferCount += 1 }
        case .income:
            switch transaction.status {
            case .confirmed: confirmedIncome += transaction.amount
            case .expected:  expectedIncome += transaction.amount
            case .estimated: estimatedIncome += transaction.amount
            }
        case .expense:
            switch transaction.status {
            case .confirmed: confirmedExpense += transaction.amount
            case .expected:  expectedExpense += transaction.amount
            case .estimated: estimatedExpense += transaction.amount
            }
        }
    }
}

/// إجمالي يوم واحد وفق قاعدة F1: المؤكد فقط يدخل في الصافي.
struct FinanceTransactionDayAggregate: Equatable {
    let dayKey: String
    var confirmedIncome: Double = 0
    var confirmedExpense: Double = 0
    var expectedIncome: Double = 0
    var expectedExpense: Double = 0
    var estimatedIncome: Double = 0
    var estimatedExpense: Double = 0
    var transferCount: Int = 0

    var netConfirmed: Double { confirmedIncome - confirmedExpense }
    var totalExpected: Double {
        expectedIncome + expectedExpense + estimatedIncome + estimatedExpense
    }

    mutating func add(_ transaction: FinanceTransaction) {
        switch transaction.type {
        case .transfer:
            transferCount += 1
        case .income:
            switch transaction.status {
            case .confirmed: confirmedIncome += transaction.amount
            case .expected:  expectedIncome += transaction.amount
            case .estimated: estimatedIncome += transaction.amount
            }
        case .expense:
            switch transaction.status {
            case .confirmed: confirmedExpense += transaction.amount
            case .expected:  expectedExpense += transaction.amount
            case .estimated: estimatedExpense += transaction.amount
            }
        }
    }
}

/// قسم يوم واحد في القائمة. لا يتكرر العنوان لأن التجميع يتم على المعاملات المرتبة.
struct FinanceTransactionDaySection: Identifiable {
    let dayKey: String
    var transactions: [FinanceTransaction]
    var aggregate: FinanceTransactionDayAggregate?

    var id: String { dayKey }
}

/// تطبيع نص عربي بسيط للبحث: يزيل التشكيل والتطويل ويوحّد الألف والياء والتاء المربوطة.
enum FinanceArabicSearch {
    private static let diacritics = CharacterSet(
        charactersIn: "\u{064B}\u{064C}\u{064D}\u{064E}\u{064F}\u{0650}\u{0651}\u{0652}\u{0670}\u{0640}"
    )

    private static let characterMap: [Character: Character] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا",
        "ى": "ي", "ؤ": "و", "ئ": "ي", "ة": "ه"
    ]

    static func normalized(_ text: String) -> String {
        var value = text.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: AppLocale.current
        )
        value = String(value.unicodeScalars.filter { !diacritics.contains($0) })
        value = String(value.map { characterMap[$0] ?? $0 })
        return value
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// استعلام شاشة كل المعاملات.
///
/// SwiftData `#Predicate` لا يدعم ربط اسم التصنيف ولا التطبيع العربي داخل الاستعلام،
/// لذلك نستخدم نطاق التاريخ فقط داخل `#Predicate` ونطبّق بقية الفلاتر والبحث في الذاكرة
/// على **نافذة مقيدة هي نطاق التاريخ المختار**، مع قراءة الجدول على دفعات
/// (`fetchLimit`/`fetchOffset`) كي لا تُحمَّل كل المعاملات في الذاكرة دفعة واحدة.
/// حد معروف: اختيار نطاق مخصص ضخم جداً قد يبطئ الفلترة في الذاكرة رغم القراءة على دفعات.
struct FinanceTransactionsQuery {
    let startDate: Date
    let endDate: Date
    let accountID: UUID?
    let categoryIDs: Set<UUID>
    let typeRaws: Set<String>
    let statusRaws: Set<String>
    let searchNeedle: String?
    let matchedSearchCategoryIDs: Set<UUID>
    let calendar: Calendar

    init(
        filter: FinanceTransactionsFilter,
        categories: [FinanceCategory],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) {
        let interval = filter.resolvedInterval(now: now, calendar: calendar)
        self.startDate = interval.start
        self.endDate = interval.end
        self.accountID = filter.accountID
        self.categoryIDs = filter.categoryIDs
        self.typeRaws = Set(filter.types.map(\.rawValue))
        self.statusRaws = Set(filter.statuses.map(\.rawValue))
        self.calendar = calendar

        let needle = FinanceArabicSearch.normalized(filter.searchText)
        if needle.isEmpty {
            self.searchNeedle = nil
            self.matchedSearchCategoryIDs = []
        } else {
            self.searchNeedle = needle
            self.matchedSearchCategoryIDs = Set(categories.filter { category in
                FinanceArabicSearch.normalized(category.nameAr).contains(needle)
                    || FinanceArabicSearch.normalized(category.nameEn).contains(needle)
            }.map(\.id))
        }
    }

    private init(
        startDate: Date,
        endDate: Date,
        accountID: UUID?,
        categoryIDs: Set<UUID>,
        typeRaws: Set<String>,
        statusRaws: Set<String>,
        searchNeedle: String?,
        matchedSearchCategoryIDs: Set<UUID>,
        calendar: Calendar
    ) {
        self.startDate = startDate
        self.endDate = endDate
        self.accountID = accountID
        self.categoryIDs = categoryIDs
        self.typeRaws = typeRaws
        self.statusRaws = statusRaws
        self.searchNeedle = searchNeedle
        self.matchedSearchCategoryIDs = matchedSearchCategoryIDs
        self.calendar = calendar
    }

    func narrowed(to interval: DateInterval) -> FinanceTransactionsQuery {
        FinanceTransactionsQuery(
            startDate: interval.start,
            endDate: interval.end,
            accountID: accountID,
            categoryIDs: categoryIDs,
            typeRaws: typeRaws,
            statusRaws: statusRaws,
            searchNeedle: searchNeedle,
            matchedSearchCategoryIDs: matchedSearchCategoryIDs,
            calendar: calendar
        )
    }

    // MARK: - Matching

    /// هل تطابق المعاملة الفلاتر والبحث الحاليين؟ تُستخدم داخل نافذة التاريخ فقط.
    func matches(_ transaction: FinanceTransaction) -> Bool {
        guard transaction.date >= startDate, transaction.date < endDate else { return false }

        if let accountID {
            guard transaction.accountID == accountID || transaction.targetAccountID == accountID else {
                return false
            }
        }

        if !categoryIDs.isEmpty {
            guard let categoryID = transaction.categoryID, categoryIDs.contains(categoryID) else {
                return false
            }
        }

        if !typeRaws.isEmpty, !typeRaws.contains(transaction.typeRaw) { return false }
        if !statusRaws.isEmpty, !statusRaws.contains(transaction.statusRaw) { return false }

        if let searchNeedle {
            let title = FinanceArabicSearch.normalized(transaction.title)
            let notes = FinanceArabicSearch.normalized(transaction.notes)
            let subcategory = FinanceArabicSearch.normalized(transaction.subcategoryName)
            var matched = title.contains(searchNeedle)
                || notes.contains(searchNeedle)
                || subcategory.contains(searchNeedle)

            if !matched, let categoryID = transaction.categoryID,
               matchedSearchCategoryIDs.contains(categoryID) {
                matched = true
            }
            guard matched else { return false }
        }

        return true
    }

    // MARK: - Fetching

    /// يجلب صفحة من المعاملات المطابقة مع موضع متابعة للصفحة التالية.
    func fetchPage(
        in context: ModelContext,
        from offset: Int,
        limit: Int
    ) throws -> FinanceTransactionsPage {
        guard limit > 0 else {
            return FinanceTransactionsPage(items: [], nextOffset: offset, isExhausted: true)
        }

        let rawBatchSize = max(limit * 4, 100)
        var items: [FinanceTransaction] = []
        var nextOffset = max(0, offset)
        var isExhausted = false

        while items.count < limit {
            let chunk = try fetchRawChunk(in: context, offset: nextOffset, limit: rawBatchSize)
            if chunk.isEmpty {
                isExhausted = true
                break
            }

            var consumed = 0
            for transaction in chunk {
                consumed += 1
                if matches(transaction) {
                    items.append(transaction)
                    if items.count == limit { break }
                }
            }
            nextOffset += consumed

            if consumed < chunk.count {
                // امتلأت الصفحة في منتصف الدفعة؛ نكمل من المعاملة التالية.
                break
            }
            if chunk.count < rawBatchSize {
                isExhausted = true
                break
            }
        }

        return FinanceTransactionsPage(items: items, nextOffset: nextOffset, isExhausted: isExhausted)
    }

    /// يقرأ نافذة التاريخ على دفعات ويجمع الملخص من كل الصفوف المطابقة (لا من الصفحة).
    func summary(in context: ModelContext, chunkSize: Int = 400) throws -> FinanceTransactionsResultSummary {
        var result = FinanceTransactionsResultSummary()
        var offset = 0
        while true {
            let chunk = try fetchRawChunk(in: context, offset: offset, limit: chunkSize)
            if chunk.isEmpty { break }
            for transaction in chunk where matches(transaction) {
                result.add(transaction)
            }
            if chunk.count < chunkSize { break }
            offset += chunk.count
        }
        return result
    }

    /// إجماليات الأيام المحمّلة. تُحسب من نافذة تضم كل صفوف تلك الأيام،
    /// حتى لو كانت معاملات اليوم موزعة على أكثر من صفحة.
    func dayAggregates(
        for dayKeys: [String],
        in context: ModelContext,
        chunkSize: Int = 400
    ) throws -> [String: FinanceTransactionDayAggregate] {
        let keys = Set(dayKeys)
        guard !keys.isEmpty else { return [:] }

        let days = keys.compactMap(DayKey.init(rawValue:)).sorted()
        guard let first = days.first, let last = days.last else { return [:] }
        let start = calendar.startOfDay(for: first.date(in: calendar.timeZone))
        guard let end = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: last.date(in: calendar.timeZone))
        ) else { return [:] }

        let narrowed = narrowed(to: DateInterval(start: start, end: end))
        var aggregates: [String: FinanceTransactionDayAggregate] = [:]
        for key in keys {
            aggregates[key] = FinanceTransactionDayAggregate(dayKey: key)
        }

        var offset = 0
        while true {
            let chunk = try narrowed.fetchRawChunk(in: context, offset: offset, limit: chunkSize)
            if chunk.isEmpty { break }
            for transaction in chunk where narrowed.matches(transaction) {
                let key = Self.dayKey(for: transaction, calendar: calendar)
                guard keys.contains(key) else { continue }
                aggregates[key]?.add(transaction)
            }
            if chunk.count < chunkSize { break }
            offset += chunk.count
        }
        return aggregates
    }

    private func fetchRawChunk(
        in context: ModelContext,
        offset: Int,
        limit: Int
    ) throws -> [FinanceTransaction] {
        var descriptor = FetchDescriptor<FinanceTransaction>(
            predicate: datePredicate,
            sortBy: [
                SortDescriptor(\FinanceTransaction.date, order: .reverse),
                SortDescriptor(\FinanceTransaction.createdAt, order: .reverse)
            ]
        )
        descriptor.fetchOffset = offset
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    /// شرط التاريخ فقط. بقية الفلاتر في الذاكرة لأنها تتضمن اسم التصنيف والتطبيع العربي
    /// وهما غير مدعومين في `#Predicate`.
    private var datePredicate: Predicate<FinanceTransaction> {
        let start = startDate
        let end = endDate
        return #Predicate<FinanceTransaction> { transaction in
            transaction.date >= start && transaction.date < end
        }
    }

    // MARK: - Grouping

    static func dayKey(for transaction: FinanceTransaction, calendar: Calendar) -> String {
        if !transaction.dayKey.isEmpty { return transaction.dayKey }
        return DayKey(date: transaction.date, timeZone: calendar.timeZone).rawValue
    }

    /// يجمّع المعاملات المرتبة في أقسام يوم واحد، دون تكرار عنوان اليوم.
    /// التجميع يعتمد على مفتاح اليوم نفسه لا على تجاور الصفوف فقط،
    /// لأن بعض الصفوف القديمة قد تحمل مفتاح يوم لا يطابق ترتيب تاريخها.
    static func groupByDay(
        _ transactions: [FinanceTransaction],
        aggregates: [String: FinanceTransactionDayAggregate],
        calendar: Calendar
    ) -> [FinanceTransactionDaySection] {
        var sections: [FinanceTransactionDaySection] = []
        var indexByDayKey: [String: Int] = [:]

        for transaction in transactions {
            let key = dayKey(for: transaction, calendar: calendar)
            if let index = indexByDayKey[key] {
                sections[index].transactions.append(transaction)
            } else {
                indexByDayKey[key] = sections.count
                sections.append(
                    FinanceTransactionDaySection(
                        dayKey: key,
                        transactions: [transaction],
                        aggregate: aggregates[key]
                    )
                )
            }
        }

        return sections.map { section in
            var updated = section
            updated.aggregate = aggregates[section.dayKey]
            return updated
        }
    }
}
