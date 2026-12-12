import Foundation

/// حساب تواريخ حدود تحديث الـ Timeline خلال الـ 24 ساعة القادمة.
nonisolated enum WidgetTimelineDates {
    /// يعيد تواريخ الحدود القادمة خلال 24 ساعة (منتصف الليل التالي لكل الودجتات،
    /// وأوقات الأذكار القادمة لودجت الأذكار)، مرتّبة تصاعدياً ودون تكرار.
    static func boundaries(
        now: Date,
        adhkarTimes: [Int] = [],
        calendar: Calendar = .gregorian()
    ) -> [Date] {
        var candidates: [Date] = []
        let todayStart = calendar.startOfDay(for: now)
        let horizon = now.addingTimeInterval(24 * 60 * 60)

        // منتصف الليل التالي لبداية اليوم الجديد (يُدرج دائماً حتى في أيام 25 ساعة عند تغيّر التوقيت الصيفي).
        if let nextMidnight = calendar.date(byAdding: .day, value: 1, to: todayStart),
           nextMidnight > now {
            candidates.append(nextMidnight)
        }

        let validMinutes = Set(adhkarTimes.filter { (0..<(24 * 60)).contains($0) })
        if !validMinutes.isEmpty {
            let dayAnchors: [Date] = [
                todayStart,
                calendar.date(byAdding: .day, value: 1, to: todayStart)
            ].compactMap { $0 }

            for dayAnchor in dayAnchors {
                let searchAnchor = dayAnchor.addingTimeInterval(-1)
                for minutes in validMinutes {
                    let hour = minutes / 60
                    let minute = minutes % 60
                    let components = DateComponents(hour: hour, minute: minute, second: 0)
                    if let target = calendar.nextDate(
                        after: searchAnchor,
                        matching: components,
                        matchingPolicy: .nextTime
                    ),
                       calendar.isDate(target, inSameDayAs: dayAnchor),
                       target > now,
                       target <= horizon {
                        candidates.append(target)
                    }
                }
            }
        }

        return Array(Set(candidates.map(\.timeIntervalSince1970)))
            .sorted()
            .map { Date(timeIntervalSince1970: $0) }
    }
}
