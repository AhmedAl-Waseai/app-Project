import SwiftUI
import SwiftData

/// شاشة حذف حساب: اختيار حساب هدف لنقل المعاملات، ومعالجة الرصيد الافتتاحي دون إسقاطه بصمت.
struct FinanceAccountDeletionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]
    @Query private var transactions: [FinanceTransaction]

    let account: FinanceAccount
    var onDeleted: (DeletedFinanceSnapshot) -> Void

    @State private var destinationID: UUID?
    @State private var initialBalanceHandling: FinanceInitialBalanceHandling = .mergeIntoDestination
    @State private var errorMessage: String?
    @State private var showsDiscardConfirmation = false

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var plan: FinanceAccountDeletionPlan {
        FinanceDeletionService.planAccountDeletion(account, transactions: transactions)
    }

    private var destinations: [FinanceAccount] {
        accounts.filter { $0.id != account.id && !$0.isArchived }
    }

    private var destination: FinanceAccount? {
        destinationID.flatMap { id in destinations.first(where: { $0.id == id }) }
    }

    private var preview: FinanceAccountTransferPreview? {
        guard let destination else { return nil }
        return FinanceDeletionService.previewAccountTransfer(
            account,
            destination: destination,
            initialBalanceHandling: initialBalanceHandling,
            transactions: transactions
        )
    }

    private var needsDestination: Bool {
        plan.hasTransactions
            || (plan.needsInitialBalanceDecision && initialBalanceHandling == .mergeIntoDestination)
    }

    private var canDelete: Bool {
        guard !needsDestination || destination != nil else { return false }
        if let preview, !preview.canProceed { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(isEnglish ? "Account" : "الحساب", value: account.name)
                    LabeledContent(isEnglish ? "Transactions" : "المعاملات", value: "\(plan.transactionCount)")
                    LabeledContent(isEnglish ? "Current Balance" : "الرصيد الحالي") {
                        Text(FinanceAnalyticsEngine.formattedAmount(plan.currentBalance))
                            .monospacedDigit()
                    }
                    if plan.needsInitialBalanceDecision {
                        LabeledContent(isEnglish ? "Opening Balance" : "الرصيد الافتتاحي") {
                            Text(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance))
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text(isEnglish ? "Summary" : "ملخص")
                } footer: {
                    if plan.hasTransactions {
                        Text(isEnglish
                            ? "Direct deletion is blocked because this account has transactions. Choose another account to move them to."
                            : "الحذف المباشر ممنوع لأن لهذا الحساب معاملات. اختر حساباً آخر لنقلها إليه.")
                    }
                }

                if plan.needsInitialBalanceDecision {
                    Section {
                        Picker(isEnglish ? "Opening Balance" : "الرصيد الافتتاحي", selection: $initialBalanceHandling) {
                            ForEach(FinanceInitialBalanceHandling.allCases) { handling in
                                Text(handling.title).tag(handling)
                            }
                        }
                        .pickerStyle(.inline)
                    } footer: {
                        Text(isEnglish
                            ? "The opening balance is never discarded silently. Merging creates one confirmed adjustment transaction on the destination."
                            : "لا يُسقط الرصيد الافتتاحي بصمت. الضمّ يُنشئ معاملة تسوية مؤكدة واحدة على الحساب الهدف.")
                    }

                    if initialBalanceHandling == .discard, plan.needsInitialBalanceDecision {
                        Label(
                            isEnglish
                                ? "\(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance)) will be discarded from your balances."
                                : "سيُتجاهل \(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance)) من أرصدتك.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(AppColors.crimson)
                    }
                }

                if needsDestination {
                    Section {
                        if destinations.isEmpty {
                            Text(isEnglish
                                ? "Add another account first, then return to move these transactions."
                                : "أضف حساباً آخر أولاً ثم عُد لنقل هذه المعاملات.")
                                .foregroundStyle(AppColors.crimson)
                        } else {
                            Picker(isEnglish ? "Move transactions to" : "نقل المعاملات إلى", selection: $destinationID) {
                                Text(isEnglish ? "Choose account" : "اختر حساباً").tag(UUID?.none)
                                ForEach(destinations) { acc in
                                    Text(acc.name).tag(UUID?.some(acc.id))
                                }
                            }
                        }
                    } header: {
                        Text(isEnglish ? "Destination Account" : "الحساب الهدف")
                    }
                }

                if let preview {
                    Section {
                        LabeledContent(isEnglish ? "Transactions moved" : "معاملات ستُنقل", value: "\(preview.movedTransactionCount)")
                        LabeledContent(isEnglish ? "Destination balance now" : "رصيد الهدف الآن") {
                            Text(FinanceAnalyticsEngine.formattedAmount(preview.destinationBalanceBefore))
                                .monospacedDigit()
                        }
                        LabeledContent(isEnglish ? "Destination balance after" : "رصيد الهدف بعد النقل") {
                            Text(FinanceAnalyticsEngine.formattedAmount(preview.destinationBalanceAfter))
                                .monospacedDigit()
                                .foregroundStyle(preview.destinationBalanceAfter >= 0 ? Color.primary : AppColors.crimson)
                        }
                        if preview.conflictingTransferCount > 0 {
                            Label(isEnglish
                                ? "\(preview.conflictingTransferCount) transfer(s) would become a transfer between the same account."
                                : "\(preview.conflictingTransferCount) تحويل سيصبح بين الحساب ونفسه.",
                                systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(AppColors.crimson)
                        }
                    } header: {
                        Text(isEnglish ? "Transfer Impact" : "أثر النقل")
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
            .navigationTitle(isEnglish ? "Delete Account" : "حذف الحساب")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                        if initialBalanceHandling == .discard,
                           abs(plan.initialBalance) > 0.0001 {
                            showsDiscardConfirmation = true
                        } else {
                            performDelete()
                        }
                    }
                    .disabled(!canDelete)
                }
            }
            .confirmationDialog(
                isEnglish ? "Discard Opening Balance?" : "تجاهل الرصيد الافتتاحي؟",
                isPresented: $showsDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button(isEnglish ? "Discard and Delete" : "تجاهل واحذف", role: .destructive) {
                    performDelete()
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: {
                Text(isEnglish
                    ? "\(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance)) will be removed from your balances and the account will be deleted. You can undo right after."
                    : "سيُزال \(FinanceAnalyticsEngine.formattedAmount(plan.initialBalance)) من أرصدتك وسيُحذف الحساب. يمكنك التراجع مباشرةً بعد الحذف.")
            }
            .onAppear {
                if destinationID == nil {
                    destinationID = destinations.first?.id
                }
            }
        }
    }

    private func performDelete() {
        do {
            let snapshot = try FinanceDeletionService.deleteAccount(
                account,
                destination: needsDestination ? destination : nil,
                initialBalanceHandling: initialBalanceHandling,
                in: context
            )
            onDeleted(snapshot)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
