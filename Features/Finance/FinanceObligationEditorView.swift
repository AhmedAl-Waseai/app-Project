import SwiftUI
import SwiftData

/// إضافة أو تعديل التزام مالي: العنوان، المبلغ، الاستحقاق، التصنيف، حساب الدفع، والتكرار.
struct FinanceObligationEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let obligation: FinanceObligation?

    @State private var title: String
    @State private var amountText: String
    @State private var dueDate: Date
    @State private var categoryID: UUID?
    @State private var accountID: UUID?
    @State private var recurrence: FinanceObligationRecurrence

    private var isEnglish: Bool { AppLanguage.current() == .english }
    private var isEditing: Bool { obligation != nil }

    init(obligation: FinanceObligation?) {
        self.obligation = obligation
        _title = State(initialValue: obligation?.title ?? "")
        _amountText = State(initialValue: {
            guard let amount = obligation?.amount else { return "" }
            return amount.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(amount))" : "\(amount)"
        }())
        _dueDate = State(initialValue: obligation?.dueDate ?? .now)
        _categoryID = State(initialValue: obligation?.categoryID)
        _accountID = State(initialValue: obligation?.accountID)
        _recurrence = State(initialValue: obligation?.recurrence ?? .none)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(isEnglish ? "Title" : "العنوان", text: $title)

                    HStack {
                        Text(isEnglish ? "Amount" : "المبلغ")
                        Spacer()
                        TextField("0", text: $amountText)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }

                    DatePicker(
                        isEnglish ? "Due Date" : "تاريخ الاستحقاق",
                        selection: $dueDate,
                        displayedComponents: .date
                    )

                    Picker(
                        isEnglish ? "Category (optional)" : "التصنيف (اختياري)",
                        selection: $categoryID
                    ) {
                        Text(isEnglish ? "No Category" : "بدون تصنيف").tag(UUID?.none)
                        ForEach(categories.filter { $0.kind == .expense && !$0.isUncategorized }) { cat in
                            Label(cat.displayName, systemImage: cat.icon).tag(UUID?.some(cat.id))
                        }
                    }
                }

                Section {
                    Picker(
                        isEnglish ? "Payment Account (optional)" : "حساب الدفع (اختياري)",
                        selection: $accountID
                    ) {
                        Text(isEnglish ? "First available account" : "أول حساب متاح").tag(UUID?.none)
                        ForEach(accounts.filter { !$0.isArchived }) { account in
                            Text(account.name).tag(UUID?.some(account.id))
                        }
                    }

                    Picker(isEnglish ? "Repeats" : "التكرار", selection: $recurrence) {
                        ForEach(FinanceObligationRecurrence.allCases) { option in
                            Label(option.title, systemImage: option.systemImage).tag(option)
                        }
                    }
                } footer: {
                    Text(isEnglish
                        ? "A recurring obligation creates the next one only after you pay it. Deleting it stops the chain."
                        : "الالتزام المتكرر يولّد التالي فقط بعد دفعه. حذفه يوقف السلسلة.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isEditing
                ? (isEnglish ? "Edit Obligation" : "تعديل الالتزام")
                : (isEnglish ? "New Obligation" : "التزام جديد"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Save" : "حفظ") { save() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSave)
                }
            }
        }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (Double(FinanceQuickEntryParser.convertArabicIndicDigits(amountText)) ?? 0) > 0
    }

    private func save() {
        let amount = Double(FinanceQuickEntryParser.convertArabicIndicDigits(amountText)) ?? 0
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard amount > 0, !cleanTitle.isEmpty else { return }

        let calendar = Calendar.gregorian()
        let anchorDay = recurrence == .monthly || recurrence == .yearly
            ? calendar.component(.day, from: dueDate)
            : 0

        if let obligation {
            obligation.title = cleanTitle
            obligation.amount = amount
            obligation.dueDate = dueDate
            obligation.categoryID = categoryID
            obligation.accountID = accountID
            obligation.recurrence = recurrence
            obligation.recurrenceAnchorDay = anchorDay
        } else {
            let newObligation = FinanceObligation(
                title: cleanTitle,
                amount: amount,
                dueDate: dueDate,
                categoryID: categoryID,
                accountID: accountID,
                recurrence: recurrence,
                recurrenceAnchorDay: anchorDay
            )
            context.insert(newObligation)
        }

        try? context.save()
        Task { await FinanceObligationReminder.refresh(in: context) }
        dismiss()
    }
}
