import Foundation
import SwiftData
import UserNotifications

/// ملخص الديون والسلف (F5).
nonisolated struct FinanceDebtSummary: Equatable, Sendable {
    let owedToMeTotal: Double
    let owedToMeRemaining: Double
    let iOweTotal: Double
    let iOweRemaining: Double
    var netPosition: Double { owedToMeRemaining - iOweRemaining }
    let activeCount: Int
    let settledCount: Int
}

nonisolated enum FinanceDebtError: LocalizedError, Equatable {
    case invalidAmount
    case overpayment(remaining: Double)
    case accountMissing

    var errorDescription: String? {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .invalidAmount:
            return isEnglish ? "Payment amount must be greater than zero." : "يجب أن يكون مبلغ السداد أكبر من صفر."
        case .overpayment(let remaining):
            let formatted = FinanceAnalyticsEngine.formattedAmount(remaining)
            return isEnglish
                ? "Payment exceeds the remaining balance (\(formatted))."
                : "مبلغ السداد يتجاوز المتبقي من الدين (\(formatted))."
        case .accountMissing:
            return isEnglish ? "Selected account was not found." : "الحساب المحدد غير موجود."
        }
    }
}

/// خدمة الديون والسلف (F5): حساب المتبقي، تسجيل الدفعات، الإغلاق التلقائي، والتذكيرات الاختيارية.
@MainActor
enum FinanceDebtService {
    static let reminderPrefix = "finance.debt."

    static func paidAmount(for debt: FinanceDebt, payments: [FinanceDebtPayment]) -> Double {
        payments
            .filter { $0.debtID == debt.id }
            .reduce(0) { $0 + $1.amount }
    }

    static func remainingAmount(for debt: FinanceDebt, payments: [FinanceDebtPayment]) -> Double {
        max(0, debt.principal - paidAmount(for: debt, payments: payments))
    }

    static func summarize(debts: [FinanceDebt], payments: [FinanceDebtPayment]) -> FinanceDebtSummary {
        var owedToMeTotal = 0.0
        var owedToMeRemaining = 0.0
        var iOweTotal = 0.0
        var iOweRemaining = 0.0
        var activeCount = 0
        var settledCount = 0

        for debt in debts {
            let remaining = debt.isSettled ? 0 : remainingAmount(for: debt, payments: payments)
            if debt.isSettled || remaining <= 0.0001 {
                settledCount += 1
            } else {
                activeCount += 1
            }
            switch debt.direction {
            case .owedToMe:
                owedToMeTotal += debt.principal
                owedToMeRemaining += remaining
            case .iOwe:
                iOweTotal += debt.principal
                iOweRemaining += remaining
            }
        }

        return FinanceDebtSummary(
            owedToMeTotal: owedToMeTotal,
            owedToMeRemaining: owedToMeRemaining,
            iOweTotal: iOweTotal,
            iOweRemaining: iOweRemaining,
            activeCount: activeCount,
            settledCount: settledCount
        )
    }

    /// يسجل دفعة سداد جزئية أو كاملة على دين، مع منع السداد الزائد، وإغلاق تلقائي عند الصفر.
    /// عند تحديد حساب، تُنشأ معاملة تحويل مؤكدة تؤثر على الرصيد دون تشويه تقارير الدخل والمصروف.
    @discardableResult
    static func recordPayment(
        debt: FinanceDebt,
        amount: Double,
        date: Date = .now,
        accountID: UUID? = nil,
        notes: String = "",
        in context: ModelContext
    ) throws -> FinanceDebtPayment {
        guard amount.isFinite, amount > 0.0001 else {
            throw FinanceDebtError.invalidAmount
        }

        let existingPayments = (try? context.fetch(FetchDescriptor<FinanceDebtPayment>())) ?? []
        let remaining = remainingAmount(for: debt, payments: existingPayments)
        guard amount <= remaining + 0.0001 else {
            throw FinanceDebtError.overpayment(remaining: remaining)
        }

        var selectedAccount: FinanceAccount?
        if let accountID {
            let accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
            guard let found = accounts.first(where: { $0.id == accountID && !$0.isArchived }) else {
                throw FinanceDebtError.accountMissing
            }
            selectedAccount = found
        }

        let isEnglish = AppLanguage.current() == .english
        var createdPayment: FinanceDebtPayment?

        try context.transaction {
            var linkedTransactionID: UUID?
            if let account = selectedAccount {
                let tx = FinanceTransaction(
                    type: .transfer,
                    status: .confirmed,
                    amount: amount,
                    date: date,
                    title: isEnglish
                        ? "Debt payment: \(debt.personName)"
                        : "سداد دين: \(debt.personName)",
                    notes: notes,
                    accountID: debt.direction == .iOwe ? account.id : nil,
                    targetAccountID: debt.direction == .owedToMe ? account.id : nil
                )
                context.insert(tx)
                linkedTransactionID = tx.id
            }

            let payment = FinanceDebtPayment(
                debtID: debt.id,
                amount: amount,
                date: date,
                accountID: selectedAccount?.id,
                transactionID: linkedTransactionID,
                notes: notes
            )
            context.insert(payment)
            createdPayment = payment

            if remaining - amount <= 0.0001 {
                debt.isSettled = true
            }
        }

        guard let createdPayment else { throw FinanceDebtError.invalidAmount }
        return createdPayment
    }

    // MARK: - Optional Due Date Reminders

    static func notificationContent(
        for debt: FinanceDebt,
        remaining: Double,
        isPrivacyLocked: Bool,
        isEnglish: Bool
    ) -> (title: String, body: String) {
        if isPrivacyLocked {
            return (
                isEnglish ? "Finance reminder" : "تذكير مالي",
                isEnglish ? "A debt due date is today." : "لديك موعد سداد دين اليوم."
            )
        }
        let amountText = FinanceAnalyticsEngine.formattedAmount(remaining)
        let title = isEnglish ? "Debt due: \(debt.personName)" : "موعد دين: \(debt.personName)"
        let body = debt.direction == .owedToMe
            ? (isEnglish ? "Expected collection: \(amountText)" : "مبلغ مستحق التحصيل: \(amountText)")
            : (isEnglish ? "Payment due: \(amountText)" : "مبلغ مستحق السداد: \(amountText)")
        return (title, body)
    }

    static func refreshReminders(
        in context: ModelContext,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(reminderPrefix) }

        let status = await center.notificationSettings().authorizationStatus
        #if os(iOS)
        let authorized = status == .authorized || status == .provisional || status == .ephemeral
        #else
        let authorized = status == .authorized || status == .provisional
        #endif

        guard authorized else {
            if !ours.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ours) }
            return
        }

        let debts = (try? context.fetch(FetchDescriptor<FinanceDebt>())) ?? []
        let payments = (try? context.fetch(FetchDescriptor<FinanceDebtPayment>())) ?? []
        let isLocked = defaults.bool(forKey: AppSettingsKeys.financePrivacyLockEnabled)
        let isEnglish = AppLanguage.current(defaults: defaults) == .english
        let sound = NotificationSoundService.notificationSound(for: .general, defaults: defaults)

        var desiredIDs: Set<String> = []
        let activeDue = debts.filter { !$0.isSettled && $0.dueDate != nil }.prefix(10)

        for debt in activeDue {
            guard let dueDate = debt.dueDate else { continue }
            let dueDay = calendar.startOfDay(for: dueDate)
            guard let fireDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: dueDay),
                  fireDate > now else { continue }

            let remaining = remainingAmount(for: debt, payments: payments)
            guard remaining > 0.0001 else { continue }

            let identifier = "\(reminderPrefix)\(debt.id.uuidString)"
            desiredIDs.insert(identifier)

            let copy = notificationContent(
                for: debt,
                remaining: remaining,
                isPrivacyLocked: isLocked,
                isEnglish: isEnglish
            )
            let content = UNMutableNotificationContent()
            content.title = copy.title
            content.body = copy.body
            content.sound = sound
            let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }

        let stale = ours.filter { !desiredIDs.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }
}
