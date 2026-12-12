import SwiftUI
import SwiftData

/// ورقة تأكيد الدفع: الحساب، المبلغ الفعلي، والتاريخ. لا تُنشئ شيئاً قبل التأكيد.
struct FinanceObligationPaymentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let obligation: FinanceObligation
    var onPaid: (FinanceObligationPaymentSnapshot?) -> Void

    @State private var amountText: String
    @State private var paymentDate: Date
    @State private var accountID: UUID?
    @State private var errorMessage: String?

    private var isEnglish: Bool { AppLanguage.current() == .english }
    private var activeAccounts: [FinanceAccount] { accounts.filter { !$0.isArchived } }

    init(
        obligation: FinanceObligation,
        onPaid: @escaping (FinanceObligationPaymentSnapshot?) -> Void
    ) {
        self.obligation = obligation
        self.onPaid = onPaid
        _amountText = State(initialValue: obligation.amount.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(obligation.amount))"
            : "\(obligation.amount)")
        _paymentDate = State(initialValue: .now)
        _accountID = State(initialValue: obligation.accountID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(isEnglish ? "Obligation" : "الالتزام", value: obligation.title)
                    LabeledContent(
                        isEnglish ? "Due Date" : "تاريخ الاستحقاق",
                        value: obligation.dueDate.formatted(
                            .dateTime.day().month(.wide).year().locale(AppLocale.current)
                        )
                    )
                }

                if activeAccounts.isEmpty {
                    Section {
                        Label(
                            isEnglish
                                ? "No active account. Create an account before paying this obligation."
                                : "لا يوجد حساب نشط. أنشئ حساباً قبل دفع هذا الالتزام.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(AppColors.crimson)
                    }
                } else {
                    Section {
                        Picker(isEnglish ? "Account" : "الحساب", selection: $accountID) {
                            ForEach(activeAccounts) { account in
                                Text(account.name).tag(UUID?.some(account.id))
                            }
                        }

                        HStack {
                            Text(isEnglish ? "Actual Amount" : "المبلغ الفعلي")
                            Spacer()
                            TextField("0", text: $amountText)
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                        }

                        DatePicker(
                            isEnglish ? "Payment Date" : "تاريخ الدفع",
                            selection: $paymentDate,
                            displayedComponents: .date
                        )
                    } footer: {
                        Text(isEnglish
                            ? "A confirmed expense will be created on the selected account and linked to this obligation."
                            : "ستُنشأ معاملة مصروف مؤكدة على الحساب المختار وتُربط بهذا الالتزام.")
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppColors.crimson)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isEnglish ? "Pay Obligation" : "دفع الالتزام")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Pay" : "دفعت") { pay() }
                        .buttonStyle(.borderedProminent)
                        .disabled(activeAccounts.isEmpty || !canPay)
                }
            }
            .onAppear {
                if let current = accountID,
                   activeAccounts.contains(where: { $0.id == current }) {
                    return
                }
                accountID = activeAccounts.first?.id
            }
        }
    }

    private var canPay: Bool {
        guard let accountID, activeAccounts.contains(where: { $0.id == accountID }) else {
            return false
        }
        return (Double(FinanceQuickEntryParser.convertArabicIndicDigits(amountText)) ?? 0) > 0
    }

    private func pay() {
        guard let accountID else { return }
        let amount = Double(FinanceQuickEntryParser.convertArabicIndicDigits(amountText)) ?? 0
        do {
            let result = try FinanceDeletionService.payObligation(
                obligation,
                amount: amount,
                date: paymentDate,
                accountID: accountID,
                in: context
            )
            onPaid(result.snapshot)
            Task { await FinanceObligationReminder.refresh(in: context) }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
