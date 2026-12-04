import Foundation

/// لقطة خفيفة للتصنيف تُستخدم في المحركات النقية القابلة للاختبار بدون SwiftData.
nonisolated struct FinanceCategorySnapshot: Identifiable, Hashable, Sendable {
    let id: UUID
    let key: String
    let nameAr: String
    let nameEn: String
    let kind: FinanceTransactionType
    let icon: String
    let colorName: String
    let keywords: [String]
    let isUncategorized: Bool

    var displayName: String {
        AppLanguage.current() == .english
            ? (nameEn.isEmpty ? nameAr : nameEn)
            : (nameAr.isEmpty ? nameEn : nameAr)
    }
}

/// لقطة قاعدة شخصية متعلّمة من تصحيحات المستخدم السابقة.
nonisolated struct FinanceRuleSnapshot: Equatable, Sendable {
    let normalizedKeyword: String
    let categoryID: UUID
    let transactionType: FinanceTransactionType
    let hitCount: Int
}

/// مستوى ثقة التصنيف الذكي المحلي.
nonisolated enum CategorizationConfidence: String, Equatable, Sendable {
    case high
    case medium
    case low
}

/// نتيجة اقتراح التصنيف الذكي.
nonisolated struct CategorySuggestion: Equatable, Sendable {
    let categoryID: UUID?
    let categoryKey: String
    let categoryName: String
    let confidence: CategorizationConfidence
    let matchedKeyword: String?
    let isLearnedRule: Bool

    var needsUserReview: Bool {
        confidence == .low || categoryID == nil
    }
}

/// محرك تصنيف المعاملات المحلي (على الجهاز بالكامل — بدون إنترنت أو خدمات خارجية).
///
/// يدمج:
/// 1. قواعد المستخدم الشخصية المتعلّمة من تصحيحاته السابقة (أولوية قصوى).
/// 2. سجل معاملات المستخدم السابقة لنفس الوصف.
/// 3. قاموس ذكي ثنائي اللغة (عربي + إنجليزي + تعبيرات محلية وأخطاء إملائية شائعة).
nonisolated enum FinanceCategorizationEngine {

    /// تطبيع النص العربي والإنجليزي (توحيد الألف والهاء والتاء المربوطة وإزالة التشكيل).
    static func normalizeText(_ text: String) -> String {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutDiacritics = lower.applyingTransform(.stripDiacritics, reverse: false) ?? lower
        var result = ""
        result.reserveCapacity(withoutDiacritics.count)
        for ch in withoutDiacritics {
            switch ch {
            case "أ", "إ", "آ": result.append("ا")
            case "ى": result.append("ي")
            case "ة": result.append("ه")
            case "ؤ": result.append("و")
            case "ئ": result.append("ي")
            case "٠": result.append("0")
            case "١": result.append("1")
            case "٢": result.append("2")
            case "٣": result.append("3")
            case "٤": result.append("4")
            case "٥": result.append("5")
            case "٦": result.append("6")
            case "٧": result.append("7")
            case "٨": result.append("8")
            case "٩": result.append("9")
            default:
                if ch.isLetter || ch.isNumber || ch == " " {
                    result.append(ch)
                } else {
                    result.append(" ")
                }
            }
        }
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// يقترح أفضل تصنيف لوصف المعاملة قبل الحفظ.
    static func suggestCategory(
        description: String,
        type: FinanceTransactionType,
        categories: [FinanceCategorySnapshot],
        learnedRules: [FinanceRuleSnapshot] = [],
        pastTransactions: [FinanceTransactionSnapshot] = []
    ) -> CategorySuggestion {
        let filteredCategories = categories.filter { $0.kind == type }
        let uncategorized = filteredCategories.first(where: \.isUncategorized)

        let normalized = normalizeText(description)
        guard !normalized.isEmpty else {
            return CategorySuggestion(
                categoryID: uncategorized?.id,
                categoryKey: uncategorized?.key ?? "uncategorized",
                categoryName: uncategorized?.displayName ?? (AppLanguage.current() == .english ? "Uncategorized" : "غير مصنّف"),
                confidence: .low,
                matchedKeyword: nil,
                isLearnedRule: false
            )
        }

        let tokens = Set(normalized.split(separator: " ").map(String.init))

        // 1) قواعد المستخدم المتعلّمة من تصحيحاته السابقة (الأعلى أولوية).
        let matchingRules = learnedRules
            .filter { $0.transactionType == type }
            .compactMap { rule -> (rule: FinanceRuleSnapshot, score: Int)? in
                let ruleKey = normalizeText(rule.normalizedKeyword)
                guard !ruleKey.isEmpty else { return nil }
                if normalized == ruleKey {
                    return (rule, 1000 + rule.hitCount * 10)
                }
                if normalized.contains(ruleKey) || tokens.contains(ruleKey) {
                    return (rule, 500 + rule.hitCount * 10 + ruleKey.count)
                }
                return nil
            }
            .sorted { $0.score > $1.score }

        if let bestRule = matchingRules.first,
           let cat = filteredCategories.first(where: { $0.id == bestRule.rule.categoryID }) {
            return CategorySuggestion(
                categoryID: cat.id,
                categoryKey: cat.key,
                categoryName: cat.displayName,
                confidence: .high,
                matchedKeyword: bestRule.rule.normalizedKeyword,
                isLearnedRule: true
            )
        }

        // 2) مطابقة سجل المعاملات السابقة لنفس الوصف أو الكلمة المفتاحية.
        var historyVotes: [UUID: Int] = [:]
        for tx in pastTransactions where tx.type == type {
            guard let catID = tx.categoryID,
                  let cat = filteredCategories.first(where: { $0.id == catID }),
                  !cat.isUncategorized else { continue }
            let txNorm = normalizeText(tx.title)
            if !txNorm.isEmpty && (txNorm == normalized || txNorm.contains(normalized) || normalized.contains(txNorm)) {
                historyVotes[catID, default: 0] += (txNorm == normalized ? 4 : 2)
            }
        }
        if let bestHistory = historyVotes.max(by: { $0.value < $1.value }),
           bestHistory.value >= 2,
           let cat = filteredCategories.first(where: { $0.id == bestHistory.key }) {
            return CategorySuggestion(
                categoryID: cat.id,
                categoryKey: cat.key,
                categoryName: cat.displayName,
                confidence: bestHistory.value >= 4 ? .high : .medium,
                matchedKeyword: normalized,
                isLearnedRule: false
            )
        }

        // 3) مطابقة الكلمات المفتاحية المدمجة والمخصصة للفئات.
        var bestCategory: FinanceCategorySnapshot?
        var bestScore = 0
        var bestKeyword: String?

        for cat in filteredCategories where !cat.isUncategorized {
            let allKeywords = cat.keywords + [cat.nameAr, cat.nameEn]
            for rawKey in allKeywords {
                let normKey = normalizeText(rawKey)
                guard !normKey.isEmpty else { continue }

                var score = 0
                if normalized == normKey {
                    score = 120
                } else if tokens.contains(normKey) {
                    score = 90 + normKey.count
                } else if normalized.contains(normKey) && normKey.count >= 3 {
                    score = 70 + normKey.count
                }

                if score > bestScore {
                    bestScore = score
                    bestCategory = cat
                    bestKeyword = rawKey
                }
            }
        }

        if let bestCategory, bestScore >= 70 {
            return CategorySuggestion(
                categoryID: bestCategory.id,
                categoryKey: bestCategory.key,
                categoryName: bestCategory.displayName,
                confidence: bestScore >= 90 ? .high : .medium,
                matchedKeyword: bestKeyword,
                isLearnedRule: false
            )
        }

        return CategorySuggestion(
            categoryID: uncategorized?.id,
            categoryKey: uncategorized?.key ?? "uncategorized",
            categoryName: uncategorized?.displayName ?? (AppLanguage.current() == .english ? "Uncategorized" : "غير مصنّف"),
            confidence: .low,
            matchedKeyword: nil,
            isLearnedRule: false
        )
    }

    /// يستخرج كلمات مفتاحية نظيفة لحفظ قاعدة شخصية عند تصحيح المستخدم للتصنيف.
    static func extractLearningKeywords(from description: String) -> [String] {
        let stopWords: Set<String> = [
            "في", "من", "الى", "على", "عن", "مع", "تم", "دفع", "شراء", "فاتوره",
            "استلمت", "دخل", "مصروف", "مبلغ", "ريال", "دولار", "for", "the", "from", "to", "in", "of", "a", "an"
        ]
        let norm = normalizeText(description)
        let words = norm
            .split(separator: " ")
            .map(String.init)
            .filter { word in
                word.count >= 2
                    && !stopWords.contains(word)
                    && Double(word) == nil
            }

        var keys: [String] = []
        if words.count >= 2 {
            keys.append(words.joined(separator: " "))
        }
        if let first = words.first, !keys.contains(first) {
            keys.append(first)
        }
        return keys
    }
}
