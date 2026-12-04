import Foundation

extension Habit {

    /// «قوة العادة» من 0 إلى 1، بأسلوب Loop: متوسط متحرك أُسّي على الأيام
    /// المجدولة. إنجاز اليوم يرفعها، واليوم الفائت يخفضها قليلاً بدل تصفيرها،
    /// فيومان فاتا لا يمحوان شهوراً من الالتزام.
    ///
    /// - الأيام غير المجدولة (أو الموقوفة) محايدة.
    /// - اليوم الحالي غير المنجز لا يُحسب فائتاً بعد.
    /// - الإنجاز في يوم غير مجدول يُحسب بونصاً.
    func strength(today: DayKey, window: Int = 365) -> Double {
        let completed = Set(logs.compactMap(\.day))
        let multiplier = pow(0.5, 1.0 / 13.0)

        var start = createdDay
        if let first = completed.min(), first < start {
            start = first
        }
        let limit = today.adding(days: -(max(window, 1) - 1))
        if start < limit {
            start = limit
        }

        var score = 0.0
        var cursor = start
        while cursor <= today {
            if completed.contains(cursor) {
                score = score * multiplier + (1 - multiplier)
            } else if cursor < today, isScheduled(on: cursor) {
                score *= multiplier
            }
            cursor = cursor.adding(days: 1)
        }
        return min(max(score, 0), 1)
    }

    func strength(today: Date = .now, calendar: Calendar = .gregorian()) -> Double {
        strength(today: DayKey(date: today, calendar: calendar))
    }

    /// القوة كنسبة مئوية صحيحة للعرض.
    func strengthPercent(today: DayKey) -> Int {
        Int((strength(today: today) * 100).rounded())
    }

    func strengthPercent(today: Date = .now, calendar: Calendar = .gregorian()) -> Int {
        strengthPercent(today: DayKey(date: today, calendar: calendar))
    }
}
