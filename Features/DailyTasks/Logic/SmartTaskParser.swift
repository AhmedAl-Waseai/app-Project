import Foundation

/// نتيجة فهم حقل المهمة الذكي. كل إشارة هنا تُعرض للمستخدم كشريحة قابلة
/// للتعديل قبل الحفظ، ولا يُثبَّت وقت بصمت.
nonisolated struct SmartTaskDetection: Equatable, Sendable {
    /// العنوان بعد إزالة الكلمات التي فُهمت.
    var title: String
    /// إزاحة بالأيام من اليوم (0 = اليوم، 1 = غداً...).
    var dayOffset: Int?
    /// يوم أسبوع قادم (1 = الأحد ... 7 = السبت).
    var weekday: Int?
    /// وقت مقترح بالدقائق من منتصف الليل.
    var timeMinutes: Int?
    /// تسمية الوقت المقترح (الفجر، العصر...).
    var timeLabel: String?
    /// أولوية خام: 1 منخفضة، 2 متوسطة، 3 عالية.
    var priorityRaw: Int?
    /// مدة تقديرية بالدقائق.
    var estimatedMinutes: Int?

    var hasAnySignal: Bool {
        dayOffset != nil
            || weekday != nil
            || timeMinutes != nil
            || priorityRaw != nil
            || estimatedMinutes != nil
    }
}

/// محلل حتمي لمهمة مكتوبة بلغة طبيعية.
///
/// أمثلة:
/// - «اتصل بالمورد بكرة العصر مهم» ← غداً + 4:00 م + أولوية عالية.
/// - «راجع التقرير 30 دقيقة» ← مدة 30 دقيقة.
/// - «اجتماع الخميس الساعة 10» ← الخميس القادم + 10:00.
nonisolated enum SmartTaskParser {

    static func parse(_ raw: String) -> SmartTaskDetection? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = SmartText.normalize(trimmed)
        guard !normalized.isEmpty else { return nil }

        var removalPatterns: [String] = []

        var dayOffset: Int?
        var weekday: Int?
        if let date = SmartDateResolver.detect(in: normalized) {
            dayOffset = date.dayOffset
            weekday = date.weekday
            removalPatterns.append(SmartText.escaped(date.matchedPhrase))
        }

        var timeMinutes: Int?
        var timeLabel: String?
        if let time = SmartTimeParser.detect(in: trimmed, normalized: normalized) {
            timeMinutes = time.minutes
            timeLabel = time.label
            removalPatterns.append(SmartText.escaped(time.matchedPhrase))
        }

        var priorityRaw: Int?
        if let priority = SmartPriorityParser.detect(in: normalized) {
            priorityRaw = priority.rawValue
            removalPatterns.append(SmartText.escaped(priority.matchedPhrase))
        }

        var estimatedMinutes: Int?
        if let duration = SmartDurationParser.detect(in: trimmed) {
            estimatedMinutes = duration.minutes
            removalPatterns.append(SmartText.escaped(duration.matchedPhrase))
        }

        let detection = SmartTaskDetection(
            title: trimmed,
            dayOffset: dayOffset,
            weekday: weekday,
            timeMinutes: timeMinutes,
            timeLabel: timeLabel,
            priorityRaw: priorityRaw,
            estimatedMinutes: estimatedMinutes
        )
        guard detection.hasAnySignal else { return nil }

        let cleaned = SmartText.cleanTitle(trimmed, removing: removalPatterns)
        var result = detection
        result.title = cleaned.isEmpty ? trimmed : cleaned
        return result
    }
}
