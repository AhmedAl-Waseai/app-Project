import Foundation

/// نتيجة فهم عنوان الهدف (الموعد المقترح فقط).
nonisolated struct SmartGoalDetection: Equatable, Sendable {
    var title: String
    /// 0 = أسبوع، 1 = شهر، 2 = ثلاثة أشهر، 3 = سنة، 4 = شهران، 5 = ستة أشهر.
    var deadlineKindRaw: Int?
    var months: Int?
    var matchedPhrase: String?

    var hasAnySignal: Bool { deadlineKindRaw != nil || months != nil }
}

/// محلل حتمي لموعد الهدف من عبارات مثل «خلال شهرين» أو «خلال 3 أشهر» أو «قبل نهاية الشهر».
nonisolated enum SmartGoalParser {

    private static let deadlinePhrases: [(phrases: [String], kind: Int, months: Int)] = [
        (["خلال شهرين", "في شهرين", "شهرين", "2 months", "two months"], 4, 2),
        (["خلال 6 اشهر", "خلال ستة اشهر", "خلال سته اشهر", "نصف سنه", "6 اشهر", "6 months", "six months"], 5, 6),
        (["خلال 3 اشهر", "خلال ثلاثه اشهر", "خلال ثلاثة أشهر", "3 اشهر", "ثلاثه اشهر", "ثلاثة أشهر", "ربع سنه", "quarter", "3 months"], 2, 3),
        (["خلال سنه", "خلال سنة", "سنه", "سنة", "year", "12 شهر", "one year"], 3, 12),
        (["خلال اسبوع", "خلال أسبوع", "اسبوع", "أسبوع", "week", "one week"], 0, 0),
        (["خلال شهر", "قبل نهاية الشهر", "شهر", "month", "30 يوم", "one month"], 1, 1)
    ]

    static func parse(_ raw: String) -> SmartGoalDetection? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = SmartText.normalize(trimmed)
        guard !normalized.isEmpty else { return nil }

        for entry in deadlinePhrases {
            if let phrase = SmartText.containsAnyPhrase(entry.phrases, in: normalized) {
                let cleaned = SmartText.cleanTitle(trimmed, removing: [SmartText.escaped(phrase)])
                return SmartGoalDetection(
                    title: cleaned.isEmpty ? trimmed : cleaned,
                    deadlineKindRaw: entry.kind,
                    months: entry.months,
                    matchedPhrase: phrase
                )
            }
        }
        return nil
    }

    /// تاريخ الموعد المقترح من نوع الفترة.
    static func targetDate(forKind kind: Int, now: Date = .now, calendar: Calendar = .gregorian()) -> Date? {
        switch kind {
        case 0: return calendar.date(byAdding: .day, value: 7, to: now)
        case 1: return calendar.date(byAdding: .month, value: 1, to: now)
        case 2: return calendar.date(byAdding: .month, value: 3, to: now)
        case 3: return calendar.date(byAdding: .year, value: 1, to: now)
        case 4: return calendar.date(byAdding: .month, value: 2, to: now)
        case 5: return calendar.date(byAdding: .month, value: 6, to: now)
        default: return nil
        }
    }
}
