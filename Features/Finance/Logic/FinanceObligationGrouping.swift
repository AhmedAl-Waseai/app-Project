import Foundation

/// مجموعة عرض الالتزامات. الحدود محسوبة على بداية اليوم المنطقي.
nonisolated enum FinanceObligationGroupKind: String, CaseIterable, Identifiable, Sendable {
    case overdue
    case soon
    case later
    case paid

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .overdue: return isEnglish ? "Overdue" : "متأخرة"
        case .soon:    return isEnglish ? "Due Soon" : "قريبة"
        case .later:   return isEnglish ? "Later" : "لاحقة"
        case .paid:    return isEnglish ? "Paid (30 days)" : "مدفوعة (30 يوماً)"
        }
    }

    var systemImage: String {
        switch self {
        case .overdue: return "exclamationmark.triangle.fill"
        case .soon:    return "clock.fill"
        case .later:   return "calendar"
        case .paid:    return "checkmark.circle.fill"
        }
    }
}

nonisolated struct FinanceObligationGroup: Identifiable {
    let kind: FinanceObligationGroupKind
    let obligations: [FinanceObligation]

    var id: FinanceObligationGroupKind { kind }
}

enum FinanceObligationGrouping {
    /// المتأخرة قبل اليوم، والقريبة من اليوم حتى 7 أيام شاملة، والمدفوعة خلال آخر 30 يوماً.
    static func groups(
        _ obligations: [FinanceObligation],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [FinanceObligationGroup] {
        let today = calendar.startOfDay(for: now)
        let soonEnd = calendar.date(byAdding: .day, value: 8, to: today) ?? today
        let paidStart = calendar.date(byAdding: .day, value: -30, to: today) ?? today

        var buckets: [FinanceObligationGroupKind: [FinanceObligation]] = [
            .overdue: [], .soon: [], .later: [], .paid: []
        ]

        for obligation in obligations {
            if obligation.isPaid {
                if obligation.dueDate >= paidStart {
                    buckets[.paid, default: []].append(obligation)
                }
                continue
            }

            let dueDay = calendar.startOfDay(for: obligation.dueDate)
            if dueDay < today {
                buckets[.overdue, default: []].append(obligation)
            } else if dueDay < soonEnd {
                buckets[.soon, default: []].append(obligation)
            } else {
                buckets[.later, default: []].append(obligation)
            }
        }

        return FinanceObligationGroupKind.allCases.compactMap { kind in
            guard var items = buckets[kind], !items.isEmpty else { return nil }
            switch kind {
            case .overdue, .soon, .later:
                items.sort { $0.dueDate < $1.dueDate }
            case .paid:
                items.sort { $0.dueDate > $1.dueDate }
            }
            return FinanceObligationGroup(kind: kind, obligations: items)
        }
    }

    static func overdueCount(_ obligations: [FinanceObligation], now: Date = .now, calendar: Calendar = .gregorian()) -> Int {
        let today = calendar.startOfDay(for: now)
        return obligations.filter { !$0.isPaid && calendar.startOfDay(for: $0.dueDate) < today }.count
    }
}
