import Foundation

/// تقدم هدف ادخار واحد (F6).
nonisolated struct FinanceSavingsGoalProgress: Equatable, Sendable {
    let goalID: UUID
    let currentSaved: Double
    let targetAmount: Double
    let remaining: Double
    let progressPercent: Double
    let suggestedMonthlyAmount: Double?
    let isCompleted: Bool
}

/// خدمة حسابات أهداف الادخار (F6) — بدون أي ربط بنظام النقاط أو المكافآت.
nonisolated enum FinanceSavingsGoalService {

    @MainActor static func progress(
        for goal: FinanceSavingsGoal,
        accounts: [FinanceAccount],
        transactions: [FinanceTransaction],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> FinanceSavingsGoalProgress {
        let currentSaved: Double
        if let linkedID = goal.linkedAccountID,
           let account = accounts.first(where: { $0.id == linkedID }) {
            currentSaved = max(0, FinanceStoreService.currentBalance(for: account, transactions: transactions))
        } else {
            currentSaved = max(0, goal.manualSaved)
        }

        let target = max(0, goal.targetAmount)
        let remaining = max(0, target - currentSaved)
        let progressPercent = target > 0 ? min(100, (currentSaved / target) * 100.0) : 0
        let isCompleted = goal.isCompleted || (target > 0 && currentSaved >= target)

        let suggestedMonthly: Double?
        if !isCompleted, remaining > 0.0001, let targetDate = goal.targetDate, targetDate > now {
            let days = max(1, calendar.dateComponents([.day], from: now, to: targetDate).day ?? 1)
            let monthsRemaining = max(1, Int(ceil(Double(days) / 30.0)))
            suggestedMonthly = remaining / Double(monthsRemaining)
        } else {
            suggestedMonthly = nil
        }

        return FinanceSavingsGoalProgress(
            goalID: goal.id,
            currentSaved: currentSaved,
            targetAmount: target,
            remaining: remaining,
            progressPercent: progressPercent,
            suggestedMonthlyAmount: suggestedMonthly,
            isCompleted: isCompleted
        )
    }
}
