import SwiftData

enum AppSchema {
    nonisolated static let models: [any PersistentModel.Type] = [
        Habit.self,
        HabitLog.self,
        HabitSchedulePeriod.self,
        ItemGroup.self,
        DailyTask.self,
        Goal.self,
        GoalTaskLink.self,
        HabitConfig.self,
        HabitProgressEntry.self,
        TaskMeta.self,
        SleepLog.self,
        SleepSchedule.self,
        SleepHabitLink.self,
        FinanceAccount.self,
        FinanceCategory.self,
        FinanceTransaction.self,
        FinanceDayStatus.self,
        FinanceCategorizationRule.self,
        FinanceBudget.self,
        FinanceObligation.self,
        FinanceRecurringRule.self,
        FinanceDebt.self,
        FinanceDebtPayment.self,
        FinanceSavingsGoal.self
    ]
}
