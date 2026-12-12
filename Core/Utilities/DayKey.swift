import Foundation

/// يوم منطقي مستقل عن المنطقة الزمنية والتوقيت الصيفي.
///
/// يُخزَّن دائماً كنص ميلادي `yyyy-MM-dd`، ولا يُشتق من منتصف ليل محلي.
/// هذا يمنع انتقال السجل إلى يوم آخر عند تغيير منطقة الجهاز الزمنية،
/// ويعطي التقارير والتذكيرات أساساً ثابتاً.
nonisolated struct DayKey: Hashable, Comparable, Codable, CustomStringConvertible, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// يقرأ مفتاحاً مخزّناً. يعيد nil إذا كان النص غير صالح.
    init?(rawValue: String) {
        let parts = rawValue.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count == 2,
              parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return nil
        }
        self.init(year: year, month: month, day: day)
    }

    /// يستخرج اليوم المنطقي من لحظة زمنية باستخدام تقويم ميلادي ثابت.
    init(date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    /// نسخة تقبل تقويماً صريحاً (يُستخدم في الاختبارات).
    init(date: Date, calendar: Calendar) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    var rawValue: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    var description: String { rawValue }

    static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// رقم يوم الأسبوع بنظام Calendar: 1 = الأحد ... 7 = السبت.
    /// اليوم التقويمي له رقم ثابت، لذلك نستخدم UTC بلا اعتماد على منطقة الجهاز.
    var weekday: Int {
        Self.utcGregorian.component(.weekday, from: utcNoon)
    }

    /// يحوّل اليوم إلى لحظة منتصف نهار محلي.
    /// منتصف النهار آمن عبر التحولات الصيفية، بخلاف منتصف الليل.
    func date(in timeZone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12
        )) ?? Date(timeIntervalSince1970: 0)
    }

    /// يضيف أياماً تقويمية باستخدام تقويم UTC، فلا يؤثر DST على النتيجة.
    func adding(days: Int) -> DayKey {
        guard days != 0 else { return self }
        guard let shifted = Self.utcGregorian.date(byAdding: .day, value: days, to: utcNoon) else {
            return self
        }
        return DayKey(date: shifted, timeZone: Self.utcTimeZone)
    }

    /// عدد الأيام من هذا اليوم إلى يوم آخر (موجب إذا كان الآخر لاحقاً).
    func distance(to other: DayKey) -> Int {
        guard let start = Self.utcGregorian.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12
        )),
        let end = Self.utcGregorian.date(from: DateComponents(
            year: other.year, month: other.month, day: other.day, hour: 12
        )) else { return 0 }
        return Self.utcGregorian.dateComponents([.day], from: start, to: end).day ?? 0
    }

    /// يُنشئ تسلسلاً متصلاً من الأيام المنطقية من `start` إلى `end` (شاملاً الطرفين).
    static func sequence(from start: DayKey, to end: DayKey) -> [DayKey] {
        guard start <= end else { return [] }
        let span = start.distance(to: end)
        guard span >= 0 else { return [] }
        return (0...span).map { start.adding(days: $0) }
    }

    static func today(now: Date = .now, calendar: Calendar = .gregorian()) -> DayKey {
        DayKey(date: now, timeZone: calendar.timeZone)
    }

    private var utcNoon: Date {
        Self.utcGregorian.date(from: DateComponents(
            year: year, month: month, day: day, hour: 12
        )) ?? Date(timeIntervalSince1970: 0)
    }

    private static let utcTimeZone = TimeZone(secondsFromGMT: 0)!

    private static let utcGregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcTimeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }()
}

extension Calendar {
    /// تقويم ميلادي ثابت الهوية مع منطقة زمنية قابلة للاختيار.
    /// لا نستخدم `Calendar.current` لأن المستخدم قد يكون على تقويم هجري.
    nonisolated static func gregorian(
        timeZone: TimeZone = .current,
        firstWeekday: Int? = nil
    ) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        if let firstWeekday {
            calendar.firstWeekday = firstWeekday
        }
        return calendar
    }
}
