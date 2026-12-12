import Foundation

/// محدد الجلسة المعروضة في ودجت الأذكار.
///
/// القاعدة المعتمدة:
/// اعرض أول جلسة **غير مكتملة** بين الجلسات التي حان وقتها؛
/// وإن لم توجد فالجلسة القادمة؛
/// وإن اكتملت الجلستان فحالة «أتممت أذكار اليوم».
nonisolated enum AdhkarWidgetPeriodResolver {
    enum Resolution: Equatable, Sendable {
        case session(period: WidgetAdhkarPeriodLink, isUpcoming: Bool)
        case allCompleted
    }

    private struct Candidate {
        let period: WidgetAdhkarPeriodLink
        let minutesFromMidnight: Int
        let status: WidgetAdhkarStatus
    }

    static func resolve(
        now: Date,
        morningTime: Int,
        eveningTime: Int,
        morningStatus: WidgetAdhkarStatus,
        eveningStatus: WidgetAdhkarStatus,
        calendar: Calendar = .gregorian()
    ) -> Resolution {
        if morningStatus == .completed && eveningStatus == .completed {
            return .allCompleted
        }

        let nowMinutes = calendar.component(.hour, from: now) * 60
            + calendar.component(.minute, from: now)

        let morning = Candidate(period: .morning, minutesFromMidnight: morningTime, status: morningStatus)
        let evening = Candidate(period: .evening, minutesFromMidnight: eveningTime, status: eveningStatus)

        // نرتّب الجلستين زمنياً ليعمل المحدد بثبات حتى في الإعدادات غير المعتادة (مثل الصباح بعد المساء).
        let chronological: [Candidate] = morning.minutesFromMidnight <= evening.minutesFromMidnight
            ? [morning, evening]
            : [evening, morning]

        // 1. أول جلسة غير مكتملة بين الجلسات التي حان وقتها.
        if let dueIncomplete = chronological.first(where: {
            nowMinutes >= $0.minutesFromMidnight && $0.status != .completed
        }) {
            return .session(period: dueIncomplete.period, isUpcoming: false)
        }

        // 2. إن لم توجد جلسة متأخرة/جارية قد حان وقتها، فاعرض الجلسة القادمة غير المكتملة.
        if let upcomingIncomplete = chronological.first(where: {
            nowMinutes < $0.minutesFromMidnight && $0.status != .completed
        }) {
            return .session(period: upcomingIncomplete.period, isUpcoming: true)
        }

        // 3. احتياطياً (نظرياً غير ممكن بعد فحص الاكتمال أعلاه): أعرض أول جلسة غير مكتملة.
        let fallback = chronological.first(where: { $0.status != .completed }) ?? morning
        return .session(period: fallback.period, isUpcoming: false)
    }
}
