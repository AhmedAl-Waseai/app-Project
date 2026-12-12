import Foundation

/// أدوات نصية مشتركة للمحللات الحتمية (بدون ذكاء اصطناعي وبدون إنترنت).
///
/// كل الدوال هنا نقية وقابلة للاختبار: تطبيع عربي، توحيد الأرقام الهندية،
/// مطابقة عبارات كاملة، وتنظيف العنوان من الكلمات التي فهمها المحلل.
nonisolated enum SmartText {

    // MARK: - التطبيع

    /// تطبيع عربي/إنجليزي: إزالة التشكيل، توحيد الهمزات والياء والتاء المربوطة،
    /// توحيد الأرقام العربية والهندية إلى أرقام لاتينية، وتحويل الترقيم إلى مسافات.
    static func normalize(_ text: String) -> String {
        let folded = text
            .lowercased()
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "ar"))

        var result = ""
        result.reserveCapacity(folded.count)
        var lastWasSpace = true

        for scalar in folded.unicodeScalars {
            let mapped: Character?
            switch scalar {
            case "أ", "إ", "آ", "ٱ": mapped = "ا"
            case "ى", "ئ": mapped = "ي"
            case "ة": mapped = "ه"
            case "ؤ": mapped = "و"
            case "ـ": mapped = nil
            case "٠": mapped = "0"
            case "١": mapped = "1"
            case "٢": mapped = "2"
            case "٣": mapped = "3"
            case "٤": mapped = "4"
            case "٥": mapped = "5"
            case "٦": mapped = "6"
            case "٧": mapped = "7"
            case "٨": mapped = "8"
            case "٩": mapped = "9"
            case "۰": mapped = "0"
            case "۱": mapped = "1"
            case "۲": mapped = "2"
            case "۳": mapped = "3"
            case "۴": mapped = "4"
            case "۵": mapped = "5"
            case "۶": mapped = "6"
            case "۷": mapped = "7"
            case "۸": mapped = "8"
            case "۹": mapped = "9"
            default:
                let character = Character(scalar)
                if character.isLetter || character.isNumber {
                    mapped = character
                } else {
                    mapped = " "
                }
            }

            guard let mapped else { continue }
            if mapped == " " {
                if !lastWasSpace {
                    result.append(" ")
                    lastWasSpace = true
                }
            } else {
                result.append(mapped)
                lastWasSpace = false
            }
        }

        if result.last == " " { result.removeLast() }
        return result
    }

    /// توحيد الأرقام فقط مع الحفاظ على علامات الترقيم (مثل `:` في الوقت).
    static func digits(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            switch character {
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
            case "۰": result.append("0")
            case "۱": result.append("1")
            case "۲": result.append("2")
            case "۳": result.append("3")
            case "۴": result.append("4")
            case "۵": result.append("5")
            case "۶": result.append("6")
            case "۷": result.append("7")
            case "۸": result.append("8")
            case "۹": result.append("9")
            case "٫": result.append(".")
            case "٬": result.append(",")
            default: result.append(character)
            }
        }
        return result
    }

    // MARK: - المطابقة

    static func tokens(_ normalized: String) -> [String] {
        normalized.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// مطابقة عبارة كاملة (كلمة أو أكثر) وليس مجرد احتواء داخل كلمة.
    static func containsPhrase(_ phrase: String, in normalized: String) -> Bool {
        let needle = normalize(phrase)
        guard !needle.isEmpty else { return false }
        return " \(normalized) ".contains(" \(needle) ")
    }

    static func containsAnyPhrase(_ phrases: [String], in normalized: String) -> String? {
        for phrase in phrases where containsPhrase(phrase, in: normalized) {
            return phrase
        }
        return nil
    }

    static func firstNumber(in text: String) -> Double? {
        let pattern = #"\d+(?:\.\d+)?"#
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        return Double(text[range])
    }

    // MARK: - تنظيف العنوان

    static func escaped(_ literal: String) -> String {
        NSRegularExpression.escapedPattern(for: literal)
    }

    /// يزيل الأنماط التي فُهمت من النص ثم ينظّف المسافات والترقيم الطرفي.
    static func cleanTitle(_ text: String, removing patterns: [String]) -> String {
        var working = text
        for pattern in patterns where !pattern.isEmpty {
            working = working.replacingOccurrences(
                of: pattern,
                with: " ",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        working = working.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )
        working = working.trimmingCharacters(in: .whitespacesAndNewlines)
        working = working.trimmingCharacters(
            in: CharacterSet(charactersIn: "،,.!?؟:;؛-–—").union(.whitespacesAndNewlines)
        )
        working = working.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )
        return working.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// كلمات التاريخ النسبي وأيام الأسبوع، مشتركة بين المهام والأهداف والمالية.
nonisolated enum SmartDateResolver {

    struct Detection: Equatable, Sendable {
        var dayOffset: Int?
        var weekday: Int?
        var matchedPhrase: String
    }

    private static let relativePhrases: [(phrase: String, offset: Int)] = [
        ("بعد بكره", 2),
        ("بعد غد", 2),
        ("بعد غدا", 2),
        ("بعد بكرة", 2),
        ("بكره", 1),
        ("بكرة", 1),
        ("غدا", 1),
        ("غداً", 1),
        ("باكر", 1),
        ("غدوه", 1),
        ("غدوة", 1),
        ("tomorrow", 1),
        ("بعد غداً", 2),
        ("الاسبوع القادم", 7),
        ("اسبوع قادم", 7),
        ("next week", 7),
        ("اليوم", 0),
        ("today", 0),
        ("امس", -1),
        ("أمس", -1),
        ("البارحه", -1),
        ("البارحة", -1),
        ("البارح", -1),
        ("yesterday", -1)
    ]

    private static let weekdayPhrases: [(phrase: String, weekday: Int)] = [
        ("الاحد", 1), ("احد", 1), ("sunday", 1),
        ("الاثنين", 2), ("اثنين", 2), ("monday", 2),
        ("الثلاثاء", 3), ("ثلاثاء", 3), ("tuesday", 3),
        ("الاربعاء", 4), ("اربعاء", 4), ("wednesday", 4),
        ("الخميس", 5), ("خميس", 5), ("thursday", 5),
        ("الجمعه", 6), ("جمعه", 6), ("friday", 6),
        ("السبت", 7), ("سبت", 7), ("saturday", 7)
    ]

    static func detect(in normalized: String) -> Detection? {
        for entry in relativePhrases where SmartText.containsPhrase(entry.phrase, in: normalized) {
            return Detection(dayOffset: entry.offset, weekday: nil, matchedPhrase: entry.phrase)
        }
        for entry in weekdayPhrases where SmartText.containsPhrase(entry.phrase, in: normalized) {
            return Detection(dayOffset: nil, weekday: entry.weekday, matchedPhrase: entry.phrase)
        }
        return nil
    }

    /// يحوّل الإشارة إلى تاريخ فعلي. يوم الأسبوع يعني الحدوث القادم (وليس اليوم نفسه).
    static func date(
        dayOffset: Int?,
        weekday: Int?,
        now: Date,
        calendar: Calendar = .gregorian()
    ) -> Date? {
        let start = calendar.startOfDay(for: now)
        if let dayOffset {
            return calendar.date(byAdding: .day, value: dayOffset, to: start)
        }
        if let weekday {
            let current = calendar.component(.weekday, from: start)
            var delta = (weekday - current + 7) % 7
            if delta == 0 { delta = 7 }
            return calendar.date(byAdding: .day, value: delta, to: start)
        }
        return nil
    }
}

/// كلمات الأوقات الشائعة (ومنها أوقات الصلاة) — تُعرض دائماً كشريحة قابلة للتعديل.
nonisolated enum SmartTimeParser {

    struct Detection: Equatable, Sendable {
        var minutes: Int
        var label: String
        var matchedPhrase: String
    }

    private struct WordTime {
        let phrases: [String]
        let minutes: Int
        let label: String
    }

    private static let wordTimes: [WordTime] = [
        WordTime(phrases: ["بعد صلاة الفجر", "بعد الفجر", "وقت الفجر", "الفجر", "فجر"], minutes: 5 * 60, label: "الفجر"),
        WordTime(phrases: ["بعد صلاة الظهر", "بعد الظهر", "وقت الظهر", "الظهر", "ظهر"], minutes: 12 * 60 + 30, label: "الظهر"),
        WordTime(phrases: ["بعد صلاة العصر", "بعد العصر", "وقت العصر", "العصر", "عصر"], minutes: 16 * 60, label: "العصر"),
        WordTime(phrases: ["بعد صلاة المغرب", "بعد المغرب", "وقت المغرب", "المغرب", "مغرب"], minutes: 18 * 60 + 15, label: "المغرب"),
        WordTime(phrases: ["بعد صلاة العشاء", "بعد العشاء", "وقت العشاء", "العشاء", "عشاء"], minutes: 20 * 60, label: "العشاء"),
        WordTime(phrases: ["بعد الاستيقاظ", "بعد الصحوه", "الصباح", "صباحا", "صباح", "morning"], minutes: 7 * 60, label: "الصباح"),
        WordTime(phrases: ["الضحى", "ضحى"], minutes: 9 * 60, label: "الضحى"),
        WordTime(phrases: ["قبل النوم", "الليل", "بالليل", "مساء", "مساءا", "evening", "night"], minutes: 21 * 60, label: "الليل"),
        WordTime(phrases: ["الظهر", "noon"], minutes: 12 * 60 + 30, label: "الظهر"),
        WordTime(phrases: ["بعد الظهر", "afternoon"], minutes: 15 * 60, label: "بعد الظهر")
    ]

    static func detect(in raw: String, normalized: String) -> Detection? {
        let digitText = SmartText.digits(raw)

        // 1) وقت صريح بصيغة 3:30 أو ٣:٣٠
        if let match = firstMatch(
            pattern: #"(?<!\d)(\d{1,2})\s*[:٫.]\s*(\d{2})(?!\d)"#,
            in: digitText
        ), let hour = Int(match.groups[0]), let minute = Int(match.groups[1]),
           (0...23).contains(hour), (0...59).contains(minute) {
            let minutes = hour * 60 + minute
            return Detection(minutes: minutes, label: formatted(minutes), matchedPhrase: match.full)
        }

        // 2) «الساعة 3» أو «الساعة 3 مساءً»
        if let match = firstMatch(
            pattern: #"الساعه?\s*(\d{1,2})(?:\s*(ص|م|صباحا|مساء|مساءا|am|pm))?"#,
            in: digitText
        ), let hour = Int(match.groups[0]) {
            var value = hour
            let marker = (match.groups.count > 1 ? match.groups[1] : "").lowercased()
            if ["م", "مساء", "مساءا", "pm"].contains(marker), value < 12 { value += 12 }
            if ["ص", "صباحا", "am"].contains(marker), value == 12 { value = 0 }
            if (0...23).contains(value) {
                let minutes = value * 60
                return Detection(minutes: minutes, label: formatted(minutes), matchedPhrase: match.full)
            }
        }

        // 3) كلمات الوقت الشائعة (الأطول أولاً حتى تُزال العبارة كاملة من العنوان).
        for word in wordTimes {
            for phrase in word.phrases where SmartText.containsPhrase(phrase, in: normalized) {
                return Detection(minutes: word.minutes, label: word.label, matchedPhrase: phrase)
            }
        }

        return nil
    }

    static func formatted(_ minutes: Int, locale: Locale = AppLocale.current) -> String {
        let clamped = min(max(minutes, 0), 1439)
        var components = DateComponents()
        components.hour = clamped / 60
        components.minute = clamped % 60
        let calendar = Calendar.gregorian()
        let date = calendar.date(from: components) ?? .now
        return date.formatted(.dateTime.hour().minute().locale(locale))
    }

    private static func firstMatch(pattern: String, in text: String) -> (full: String, groups: [String])? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let fullRange = Range(match.range, in: text) else {
            return nil
        }
        var groups: [String] = []
        for index in 1..<match.numberOfRanges {
            if let groupRange = Range(match.range(at: index), in: text) {
                groups.append(String(text[groupRange]))
            } else {
                groups.append("")
            }
        }
        return (String(text[fullRange]), groups)
    }
}

/// مدة تقديرية: «20 دقيقة»، «ساعة ونصف»، «نصف ساعة».
nonisolated enum SmartDurationParser {

    struct Detection: Equatable, Sendable {
        var minutes: Int
        var matchedPhrase: String
    }

    static func detect(in raw: String) -> Detection? {
        let text = SmartText.digits(raw)

        if let match = firstMatch(
            pattern: #"(?<![\p{Arabic}A-Za-z])(\d+(?:\.\d+)?)\s*(دقيقة|دقائق|دقيقه|دقايق|دقائق|دق|د|minutes|minute|mins|min|m)(?![\p{Arabic}A-Za-z])"#,
            in: text
        ), let value = Double(match.groups[0]) {
            return Detection(minutes: max(1, Int(value.rounded())), matchedPhrase: match.full)
        }

        if let match = firstMatch(
            pattern: #"(?<![\p{Arabic}A-Za-z])(\d+(?:\.\d+)?)\s*(ساعة|ساعات|ساعه|ساعتين|hours|hour|hrs|hr|h)(?![\p{Arabic}A-Za-z])"#,
            in: text
        ), let value = Double(match.groups[0]) {
            return Detection(minutes: max(1, Int((value * 60).rounded())), matchedPhrase: match.full)
        }

        for phrase in ["نصف ساعة", "نصف ساعه", "half an hour", "half hour"] {
            if let range = text.range(of: phrase, options: [.caseInsensitive]) {
                return Detection(minutes: 30, matchedPhrase: String(text[range]))
            }
        }
        for phrase in ["ساعتين", "two hours", "2 hours"] {
            if let range = text.range(of: phrase, options: [.caseInsensitive]) {
                return Detection(minutes: 120, matchedPhrase: String(text[range]))
            }
        }
        for phrase in ["ساعة", "ساعه", "an hour", "one hour"] {
            if let range = text.range(of: phrase, options: [.caseInsensitive]) {
                return Detection(minutes: 60, matchedPhrase: String(text[range]))
            }
        }

        return nil
    }

    private static func firstMatch(pattern: String, in text: String) -> (full: String, groups: [String])? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let fullRange = Range(match.range, in: text) else {
            return nil
        }
        var groups: [String] = []
        for index in 1..<match.numberOfRanges {
            if let groupRange = Range(match.range(at: index), in: text) {
                groups.append(String(text[groupRange]))
            } else {
                groups.append("")
            }
        }
        return (String(text[fullRange]), groups)
    }
}

/// أولوية المهمة من كلمات مثل «مهم» و«عاجل».
nonisolated enum SmartPriorityParser {

    struct Detection: Equatable, Sendable {
        var rawValue: Int
        var matchedPhrase: String
    }

    private static let highPhrases = [
        "مهم جدا", "مهم جداً", "اولويه عاليه", "أولوية عالية", "ضروري", "عاجل", "طارئ",
        "high priority", "urgent", "important", "asap"
    ]
    private static let mediumPhrases = ["متوسطه", "متوسطة", "medium priority", "medium"]
    private static let lowPhrases = ["منخفضه", "منخفضة", "لاحقا", "لاحقاً", "low priority", "low"]

    static func detect(in normalized: String) -> Detection? {
        if let phrase = SmartText.containsAnyPhrase(highPhrases, in: normalized) {
            return Detection(rawValue: 3, matchedPhrase: phrase)
        }
        // «مهم» يجب أن تكون كلمة مستقلة حتى لا تلتقط «مهمة».
        if SmartText.tokens(normalized).contains("مهم") {
            return Detection(rawValue: 3, matchedPhrase: "مهم")
        }
        if let phrase = SmartText.containsAnyPhrase(mediumPhrases, in: normalized) {
            return Detection(rawValue: 2, matchedPhrase: phrase)
        }
        if let phrase = SmartText.containsAnyPhrase(lowPhrases, in: normalized) {
            return Detection(rawValue: 1, matchedPhrase: phrase)
        }
        return nil
    }
}
