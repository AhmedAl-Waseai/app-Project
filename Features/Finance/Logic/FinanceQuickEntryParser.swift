import Foundation

/// نتيجة تحليل الإدخال النصي السريع قبل تأكيد المستخدم وحفظه.
nonisolated struct ParsedQuickTransaction: Equatable, Sendable {
    var rawText: String
    var type: FinanceTransactionType?
    var amount: Double?
    var cleanTitle: String
    var suggestedWorkType: String
    var suggestedAccountCue: String? = nil
    var categorySuggestion: CategorySuggestion
    var date: Date

    var needsAmount: Bool {
        amount == nil || (amount ?? 0) <= 0
    }

    var needsType: Bool {
        type == nil
    }

    var isReadyForConfirmation: Bool {
        !needsAmount && !needsType && !cleanTitle.isEmpty
    }
}

/// محلل الإدخال الطبيعي السريع باللغتين العربية والإنجليزية.
///
/// أمثلة مدعومة:
/// - "Petrol 5000" -> مصروف، 5000، المواصلات والوقود
/// - "بنزين ٥٠٠٠" -> مصروف، 5000، المواصلات والوقود
/// - "Received 15000 from freelance work" -> دخل، 15000، عمل حر
/// - "استلمت 15000 من عمل حر" -> دخل، 15000، عمل حر
/// - "تحويل 10000 للادخار" -> تحويل، 10000
nonisolated enum FinanceQuickEntryParser {

    static func parse(
        _ input: String,
        categories: [FinanceCategorySnapshot],
        learnedRules: [FinanceRuleSnapshot] = [],
        pastTransactions: [FinanceTransactionSnapshot] = [],
        now: Date = .now
    ) -> ParsedQuickTransaction {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedForNumbers = convertArabicIndicDigits(trimmed)

        let extractedAmount = extractAmount(from: normalizedForNumbers)
        let cleanedText = removeAmountTokens(from: normalizedForNumbers)
        let normClean = FinanceCategorizationEngine.normalizeText(cleanedText)

        let detectedType = detectType(from: normClean)
        let effectiveType = detectedType ?? (extractedAmount != nil ? .expense : nil)

        let workType = extractWorkType(from: cleanedText, type: effectiveType)
        let displayTitle = cleanDescription(cleanedText, fallback: workType)

        let suggestion: CategorySuggestion
        if let effectiveType, effectiveType != .transfer {
            suggestion = FinanceCategorizationEngine.suggestCategory(
                description: displayTitle.isEmpty ? cleanedText : displayTitle,
                type: effectiveType,
                categories: categories,
                learnedRules: learnedRules,
                pastTransactions: pastTransactions
            )
        } else {
            suggestion = CategorySuggestion(
                categoryID: nil,
                categoryKey: "transfer",
                categoryName: AppLanguage.current() == .english ? "Account Transfer" : "تحويل بين الحسابات",
                confidence: .high,
                matchedKeyword: nil,
                isLearnedRule: false
            )
        }

        let accountCue = detectAccountCue(from: normClean)

        return ParsedQuickTransaction(
            rawText: trimmed,
            type: detectedType ?? (extractedAmount != nil && !displayTitle.isEmpty ? .expense : nil),
            amount: extractedAmount,
            cleanTitle: displayTitle,
            suggestedWorkType: workType,
            suggestedAccountCue: accountCue,
            categorySuggestion: suggestion,
            date: now
        )
    }

    static func convertArabicIndicDigits(_ text: String) -> String {
        var output = ""
        output.reserveCapacity(text.count)
        for ch in text {
            switch ch {
            case "٠": output.append("0")
            case "١": output.append("1")
            case "٢": output.append("2")
            case "٣": output.append("3")
            case "٤": output.append("4")
            case "٥": output.append("5")
            case "٦": output.append("6")
            case "٧": output.append("7")
            case "٨": output.append("8")
            case "٩": output.append("9")
            case "٫": output.append(".")
            case "٬": output.append(",")
            default:  output.append(ch)
            }
        }
        return output
    }

    private static let amountRegex: NSRegularExpression? = {
        let pattern = #"(?<![A-Za-z\p{Arabic}])(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?(?![A-Za-z\p{Arabic}])"#
        return try? NSRegularExpression(pattern: pattern)
    }()

    private static let normalizedTransferCues: [String] = [
        "تحويل", "حولت", "نقل", "ادخار", "transfer", "moved to savings", "savings transfer"
    ].map { FinanceCategorizationEngine.normalizeText($0) }

    private static let normalizedIncomeCues: [String] = [
        "استلمت", "دخل", "ايراد", "ارباح", "ربح", "راتب", "مكافاه", "عموله",
        "عمل حر", "فريلانس", "زبون", "عميل", "مبيعات", "اجره", "قبضت", "وصلني",
        "received", "earned", "income", "salary", "freelance", "commission", "client", "payment", "profit", "sales", "bonus"
    ].map { FinanceCategorizationEngine.normalizeText($0) }

    private static let normalizedExpenseCues: [String] = [
        "دفعت", "صرف", "مصروف", "شراء", "اشتريت", "فاتوره", "بنزين", "بترول", "غداء", "فطور", "عشاء",
        "سوبرماركت", "بقاله", "كهرباء", "انترنت", "دواء", "علاج", "ملابس", "ايجار", "رسوم", "صيانه",
        "paid", "spent", "bought", "expense", "petrol", "fuel", "gas", "lunch", "dinner", "coffee",
        "supermarket", "groceries", "bill", "electricity", "internet", "medicine", "clothes", "rent", "school", "maintenance"
    ].map { FinanceCategorizationEngine.normalizeText($0) }

    private static let normalizedWorkKeywords: [(cue: String, labelAr: String, labelEn: String)] = [
        ("عمل حر", "عمل حر", "Freelance"),
        ("فريلانس", "عمل حر", "Freelance"),
        ("freelance", "عمل حر", "Freelance"),
        ("راتب", "راتب", "Salary"),
        ("salary", "راتب", "Salary"),
        ("مبيعات", "مبيعات", "Sales"),
        ("sales", "مبيعات", "Sales"),
        ("عموله", "عمولة", "Commission"),
        ("commission", "عمولة", "Commission"),
        ("عميل", "عمل عميل", "Client Work"),
        ("client", "عمل عميل", "Client Work"),
        ("مشروع", "مشروع", "Project"),
        ("project", "مشروع", "Project")
    ].map { (FinanceCategorizationEngine.normalizeText($0.0), $0.1, $0.2) }

    private static func extractAmount(from text: String) -> Double? {
        guard let regex = amountRegex else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, range: range)
        guard let match = matches.last, let swiftRange = Range(match.range, in: text) else { return nil }
        let rawNumber = String(text[swiftRange]).replacingOccurrences(of: ",", with: "")
        guard let value = Double(rawNumber), value > 0 else { return nil }
        return value
    }

    private static func removeAmountTokens(from text: String) -> String {
        guard let regex = amountRegex else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let stripped = regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
        return stripped.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let normalizedAccountCues: [(cue: String, kindKey: String)] = [
        ("محفظتي", "wallet"), ("محفظه", "wallet"), ("wallet", "wallet"),
        ("نقدي", "cash"), ("كاش", "cash"), ("cash", "cash"),
        ("بنك", "bank"), ("البنكي", "bank"), ("مصرف", "bank"), ("bank", "bank"),
        ("ادخار", "savings"), ("توفير", "savings"), ("savings", "savings")
    ].map { (FinanceCategorizationEngine.normalizeText($0.0), $0.1) }

    private static func detectAccountCue(from normalized: String) -> String? {
        for item in normalizedAccountCues {
            if normalized.contains(item.cue) {
                return item.kindKey
            }
        }
        return nil
    }

    private static func detectType(from normalized: String) -> FinanceTransactionType? {
        if normalizedTransferCues.contains(where: { normalized.contains($0) }) {
            return .transfer
        }
        if normalizedIncomeCues.contains(where: { normalized.contains($0) }) {
            return .income
        }
        if normalizedExpenseCues.contains(where: { normalized.contains($0) }) {
            return .expense
        }
        return nil
    }

    private static func extractWorkType(from cleanedText: String, type: FinanceTransactionType?) -> String {
        guard type == .income else { return "" }
        let norm = FinanceCategorizationEngine.normalizeText(cleanedText)
        let isEnglish = AppLanguage.current() == .english
        for item in normalizedWorkKeywords {
            if norm.contains(item.cue) {
                return isEnglish ? item.labelEn : item.labelAr
            }
        }
        return ""
    }

    private static func cleanDescription(_ text: String, fallback: String) -> String {
        let fillerPrefixes = [
            "استلمت من ", "استلمت ", "قبضت من ", "قبضت ", "دفعت ل", "دفعت ", "اشتريت ",
            "received from ", "received ", "earned from ", "earned ", "paid for ", "paid ", "spent on ", "spent "
        ]
        var working = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = working.lowercased()
        for prefix in fillerPrefixes {
            if lower.hasPrefix(prefix) {
                working = String(working.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        let result = working.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespaces))
        return result.isEmpty ? fallback : result
    }
}
