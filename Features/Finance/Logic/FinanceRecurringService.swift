import Foundation
import SwiftData

/// تقرير تشغيل توليد المعاملات المتكررة.
nonisolated struct FinanceRecurringGenerationReport: Equatable, Sendable {
    let generatedCount: Int
    let wasCapped: Bool
    let cappedRuleTitles: [String]
}

/// خدمة توليد وإدارة المعاملات المتكررة (F4).
@MainActor
enum FinanceRecurringService {
    static let maxCatchUpPerRule = 12

    static func generationKey(ruleID: UUID, dayKey: String) -> String {
        "\(ruleID.uuidString)|\(dayKey)"
    }

    /// يولّد المعاملات المستحقة حتى `now` بشكل آمن وممنوع التكرار (idempotent)،
    /// وبحد أقصى 12 حدثاً لكل قاعدة في التشغيل الواحد.
    @discardableResult
    static func generateDueTransactions(
        in context: ModelContext,
        upTo now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> FinanceRecurringGenerationReport {
        let rules = (try? context.fetch(FetchDescriptor<FinanceRecurringRule>())) ?? []
        let enabledRules = rules.filter { $0.isEnabled && $0.amount.isFinite && $0.amount > 0 }
        guard !enabledRules.isEmpty else {
            return FinanceRecurringGenerationReport(generatedCount: 0, wasCapped: false, cappedRuleTitles: [])
        }

        let existingTxs = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        var existingKeys = Set(existingTxs.compactMap { $0.generatedKey.isEmpty ? nil : $0.generatedKey })

        let todayKey = DayKey(date: now, timeZone: calendar.timeZone)
        var totalGenerated = 0
        var cappedTitles: [String] = []
        var didMutate = false

        for rule in enabledRules {
            let anchorDay = rule.anchorDay > 0
                ? rule.anchorDay
                : max(1, calendar.component(.day, from: rule.startDate))

            let startComps = calendar.dateComponents([.hour, .minute, .second], from: rule.startDate)
            let endKey = rule.endDate.map { DayKey(date: $0, timeZone: calendar.timeZone) }

            var nextDate: Date?
            if rule.lastGeneratedDayKey.isEmpty {
                nextDate = rule.startDate
            } else if let lastDay = DayKey(rawValue: rule.lastGeneratedDayKey) {
                let lastBase = lastDay.date(in: calendar.timeZone)
                let lastWithTime = calendar.date(
                    bySettingHour: startComps.hour ?? 9,
                    minute: startComps.minute ?? 0,
                    second: startComps.second ?? 0,
                    of: lastBase
                ) ?? lastBase
                nextDate = rule.frequency.nextOccurrence(after: lastWithTime, anchorDay: anchorDay, calendar: calendar)
            } else {
                nextDate = rule.startDate
            }

            var generatedForRule = 0
            while let occurrenceDate = nextDate {
                let occKey = DayKey(date: occurrenceDate, timeZone: calendar.timeZone)
                guard occKey <= todayKey else { break }
                if let endKey, occKey > endKey { break }

                if generatedForRule >= maxCatchUpPerRule {
                    cappedTitles.append(rule.title)
                    break
                }

                let uniqueKey = generationKey(ruleID: rule.id, dayKey: occKey.rawValue)
                if !existingKeys.contains(uniqueKey) {
                    let status: FinanceConfirmationStatus = rule.requiresConfirmation ? .expected : .confirmed
                    let tx = FinanceTransaction(
                        type: rule.type,
                        status: status,
                        amount: rule.amount,
                        date: occurrenceDate,
                        dayKey: occKey.rawValue,
                        title: rule.title,
                        categoryID: rule.categoryID,
                        accountID: rule.accountID,
                        targetAccountID: rule.targetAccountID,
                        recurringRuleID: rule.id,
                        generatedKey: uniqueKey,
                        createdAt: now,
                        updatedAt: now
                    )
                    context.insert(tx)
                    existingKeys.insert(uniqueKey)
                    totalGenerated += 1
                    generatedForRule += 1
                    didMutate = true
                }

                if rule.lastGeneratedDayKey != occKey.rawValue {
                    rule.lastGeneratedDayKey = occKey.rawValue
                    didMutate = true
                }

                nextDate = rule.frequency.nextOccurrence(after: occurrenceDate, anchorDay: anchorDay, calendar: calendar)
            }
        }

        if didMutate {
            try? context.save()
        }

        return FinanceRecurringGenerationReport(
            generatedCount: totalGenerated,
            wasCapped: !cappedTitles.isEmpty,
            cappedRuleTitles: cappedTitles
        )
    }

    /// يحسب الموعد القادم المتوقع للقاعدة لعرضه في الواجهة.
    static func nextScheduledDate(
        for rule: FinanceRecurringRule,
        calendar: Calendar = .gregorian()
    ) -> Date? {
        guard rule.isEnabled else { return nil }
        let anchorDay = rule.anchorDay > 0
            ? rule.anchorDay
            : max(1, calendar.component(.day, from: rule.startDate))

        let candidate: Date?
        if rule.lastGeneratedDayKey.isEmpty {
            candidate = rule.startDate
        } else if let lastDay = DayKey(rawValue: rule.lastGeneratedDayKey) {
            let comps = calendar.dateComponents([.hour, .minute, .second], from: rule.startDate)
            let lastBase = lastDay.date(in: calendar.timeZone)
            let lastWithTime = calendar.date(
                bySettingHour: comps.hour ?? 9,
                minute: comps.minute ?? 0,
                second: comps.second ?? 0,
                of: lastBase
            ) ?? lastBase
            candidate = rule.frequency.nextOccurrence(after: lastWithTime, anchorDay: anchorDay, calendar: calendar)
        } else {
            candidate = rule.startDate
        }

        guard let candidate else { return nil }
        if let endDate = rule.endDate,
           DayKey(date: candidate, timeZone: calendar.timeZone) > DayKey(date: endDate, timeZone: calendar.timeZone) {
            return nil
        }
        return candidate
    }
}
