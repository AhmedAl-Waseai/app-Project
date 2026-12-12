import Foundation

/// نتيجة فهم حقل العادة الذكي.
nonisolated struct SmartHabitDetection: Equatable, Sendable {
    /// الاسم بعد إزالة ما فُهم (المدة/العدد/الإشارة/التكرار).
    var name: String
    /// نوع العادة الخام كما في `HabitKind`: 0 نعم/لا، 1 بعدد، 2 بمدة، 3 تجنب.
    var kindRaw: Int?
    /// الهدف اليومي للعادة العددية أو الزمنية.
    var target: Int?
    /// وحدة العد (كوب، صفحة، دقيقة...).
    var unit: String
    /// الإشارة المقترحة («بعد صلاة الفجر»...).
    var cue: String?
    /// أيام التكرار إن ذُكرت (1 = الأحد ... 7 = السبت).
    var weekdays: [Int]?

    var hasAnySignal: Bool {
        kindRaw != nil || cue != nil || weekdays != nil
    }
}

/// محلل حتمي لعادة مكتوبة بلغة طبيعية، بلهجة يمنية شائعة وأرقام هندية.
///
/// أمثلة:
/// - «اقرأ 20 دقيقة» ← بمدة 20 دقيقة.
/// - «اشرب 8 أكواب» ← بعدد 8، الوحدة كوب.
/// - «بدون سكر» / «لا أدخن» ← عادة تجنّب.
/// - «بعد الفجر أقرأ وردي» ← الإشارة «بعد صلاة الفجر».
nonisolated enum SmartHabitParser {

    private static let unitAliases: [(aliases: [String], unit: String)] = [
        (["اكواب", "أكواب", "كوب", "كوبه", "كوبين"], "كوب"),
        (["صفحات", "صفحه", "صفحة", "صفحتين"], "صفحة"),
        (["مرات", "مره", "مرة", "مرتين"], "مرة"),
        (["خطوات", "خطوه", "خطوة"], "خطوة"),
        (["ايات", "آيات", "ايه", "آية"], "آية"),
        (["اذكار", "أذكار", "ذكر", "اذكار"], "ذكر"),
        (["لتر", "لترين", "ليتر"], "لتر"),
        (["كيلو", "كجم", "كيلوجرام"], "كيلو"),
        (["تمارين", "تمرين"], "تمرين"),
        (["حلقات", "حلقه", "حلقة"], "حلقة"),
        (["اجزاء", "جزء"], "جزء"),
        (["سور", "سوره", "سورة"], "سورة"),
        (["ركعات", "ركعه", "ركعة"], "ركعة"),
        (["دقايق", "دقائق", "دقيقه", "دقيقة", "دق"], "دقيقة")
    ]

    private static let cuePhrases: [(phrases: [String], cue: String)] = [
        (["بعد صلاة الفجر", "بعد الفجر", "عقب الفجر", "بعد صلاه الفجر"], "بعد صلاة الفجر"),
        (["بعد صلاة الظهر", "بعد الظهر", "عقب الظهر"], "بعد صلاة الظهر"),
        (["بعد صلاة العصر", "بعد العصر", "عقب العصر"], "بعد صلاة العصر"),
        (["بعد صلاة المغرب", "بعد المغرب", "عقب المغرب"], "بعد صلاة المغرب"),
        (["بعد صلاة العشاء", "بعد العشاء", "عقب العشاء"], "بعد صلاة العشاء"),
        (["بعد الاستيقاظ", "بعد الصحوه", "بعد ما اصحى"], "بعد الاستيقاظ"),
        (["قبل النوم", "قبل ما انام"], "قبل النوم"),
        (["بعد الغدا", "بعد الغداء"], "بعد الغداء"),
        (["بعد العصر"], "بعد صلاة العصر")
    ]

    static func parse(_ raw: String) -> SmartHabitDetection? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = SmartText.normalize(trimmed)
        guard !normalized.isEmpty else { return nil }

        var removalPatterns: [String] = []

        // 1) عادة تجنّب: «بدون سكر» أو «لا أدخن» أو «قهوة بدون سكر».
        let tokens = SmartText.tokens(normalized)
        let isNegative = SmartText.containsPhrase("بدون", in: normalized)
            || SmartText.containsPhrase("بلا", in: normalized)
            || ["لا", "ما", "بطلت", "وقفت", "امتنعت"].contains(tokens.first ?? "")
            || normalized.hasPrefix("لا ")
            || normalized.hasPrefix("ما ")

        // 2) المدة: «اقرأ 20 دقيقة».
        var kindRaw: Int?
        var target: Int?
        var unit = ""
        if let duration = SmartDurationParser.detect(in: trimmed) {
            kindRaw = 2
            target = duration.minutes
            unit = "دقيقة"
            removalPatterns.append(SmartText.escaped(duration.matchedPhrase))
        } else if let counted = countDetection(in: trimmed) {
            kindRaw = 1
            target = counted.count
            unit = counted.unit
            removalPatterns.append(SmartText.escaped(counted.matchedPhrase))
        }

        if isNegative {
            kindRaw = 3
            target = nil
            unit = ""
            removalPatterns.removeAll()
        }

        // 3) الإشارة: «بعد الفجر».
        var cue: String?
        for entry in cuePhrases {
            if let phrase = SmartText.containsAnyPhrase(entry.phrases, in: normalized) {
                cue = entry.cue
                removalPatterns.append(SmartText.escaped(phrase))
                break
            }
        }

        // 4) أيام التكرار.
        var weekdays: [Int]?
        if let phrase = SmartText.containsAnyPhrase(["كل يوم", "يوميا", "يومياً", "daily", "every day"], in: normalized) {
            weekdays = Array(1...7)
            removalPatterns.append(SmartText.escaped(phrase))
        } else if let phrase = SmartText.containsAnyPhrase(["ايام العمل", "ايام الدوام", "weekdays"], in: normalized) {
            weekdays = [1, 2, 3, 4, 5]
            removalPatterns.append(SmartText.escaped(phrase))
        } else if let phrase = SmartText.containsAnyPhrase(["عطله", "نهايه الاسبوع", "الويكند", "weekend"], in: normalized) {
            weekdays = [6, 7]
            removalPatterns.append(SmartText.escaped(phrase))
        } else if let date = SmartDateResolver.detect(in: normalized), let weekday = date.weekday {
            weekdays = [weekday]
            removalPatterns.append(SmartText.escaped(date.matchedPhrase))
        }

        let detection = SmartHabitDetection(
            name: trimmed,
            kindRaw: kindRaw,
            target: target,
            unit: unit,
            cue: cue,
            weekdays: weekdays
        )
        guard detection.hasAnySignal else { return nil }

        let cleaned = SmartText.cleanTitle(trimmed, removing: removalPatterns)
        var result = detection
        result.name = cleaned.isEmpty ? trimmed : cleaned
        return result
    }

    // MARK: - العدد

    private struct CountDetection {
        var count: Int
        var unit: String
        var matchedPhrase: String
    }

    private static func countDetection(in raw: String) -> CountDetection? {
        let text = SmartText.digits(raw)
        guard let regex = try? NSRegularExpression(
            pattern: #"(?<![\p{Arabic}A-Za-z])(\d+(?:\.\d+)?)\s*([\p{Arabic}A-Za-z]+)"#,
            options: [.caseInsensitive]
        ) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let fullRange = Range(match.range, in: text),
              let numberRange = Range(match.range(at: 1), in: text),
              let wordRange = Range(match.range(at: 2), in: text),
              let value = Double(text[numberRange]) else {
            return nil
        }

        let word = SmartText.normalize(String(text[wordRange]))
        if isTimeUnit(word) { return nil }

        let normalizedUnit = unitAliases.first { entry in
            entry.aliases.contains { alias in SmartText.normalize(alias) == word }
        }?.unit ?? String(text[wordRange])

        return CountDetection(
            count: max(1, Int(value.rounded())),
            unit: normalizedUnit,
            matchedPhrase: String(text[fullRange])
        )
    }

    private static func isTimeUnit(_ word: String) -> Bool {
        ["دقيقه", "دقيقة", "دقايق", "دقائق", "ساعه", "ساعة", "ساعات", "minute", "minutes", "hour", "hours"]
            .contains(word)
    }
}
