import Foundation

enum Weekday {
    /// أيام العمل الافتراضية (الأحد إلى الخميس).
    static let workdays: Set<Int> = [1, 2, 3, 4, 5]
    /// نهاية الأسبوع (الجمعة والسبت).
    static let weekend: Set<Int> = [6, 7]

    /// أيام الأسبوع (1...7) مرتبة حسب بداية الأسبوع في إعدادات الجهاز
    static func ordered(
        calendar: Calendar = .gregorian(firstWeekday: Calendar.current.firstWeekday)
    ) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    /// الاسم المختصر بلغة التطبيق، مع احترام إعدادات التقويم في الجهاز.
    static func shortName(
        _ weekday: Int,
        calendar: Calendar = .gregorian(firstWeekday: Calendar.current.firstWeekday)
    ) -> String {
        var calendar = calendar
        calendar.locale = AppLocale.arabic
        return calendar.shortWeekdaySymbols[weekday - 1]
    }

    /// الاسم الكامل ليوم الأسبوع.
    static func fullName(
        _ weekday: Int,
        calendar: Calendar = .gregorian(firstWeekday: Calendar.current.firstWeekday)
    ) -> String {
        var calendar = calendar
        calendar.locale = AppLocale.arabic
        return calendar.weekdaySymbols[weekday - 1]
    }
}
