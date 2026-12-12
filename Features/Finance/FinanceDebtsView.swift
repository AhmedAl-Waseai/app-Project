import SwiftUI
import SwiftData

/// شاشة الديون والسلف (F5): إجماليات لي وعليّ، صافي الموقف، قائمة الأشخاص، تفاصيل السداد الجزئي، وتذكير اختياري.
struct FinanceDebtsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme

    @Query(sort: \FinanceDebt.createdAt, order: .reverse) private var debts: [FinanceDebt]
    @Query(sort: \FinanceDebtPayment.date, order: .reverse) private var payments: [FinanceDebtPayment]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let hideAmounts: Bool

    private enum DebtFilterTab: String, CaseIterable, Identifiable {
        case all
        case owedToMe
        case iOwe
        case settled

        var id: String { rawValue }

        func title(isEnglish: Bool) -> String {
            switch self {
            case .all:      return isEnglish ? "Active" : "النشطة"
            case .owedToMe: return isEnglish ? "Owed to Me" : "لي"
            case .iOwe:     return isEnglish ? "I Owe" : "عليّ"
            case .settled:  return isEnglish ? "Settled" : "المغلقة"
            }
        }
    }

    @State private var selectedTab: DebtFilterTab = .all
    @State private var showsCreator = false
    @State private var selectedDebt: FinanceDebt?
    @State private var pendingDeletion: FinanceDebt?
    @State private var undoNotice: FinanceUndoNotice?

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(hideAmounts: Bool = false) {
        self.hideAmounts = hideAmounts
    }

    private var summary: FinanceDebtSummary {
        FinanceDebtService.summarize(debts: debts, payments: payments)
    }

    private var filteredDebts: [FinanceDebt] {
        debts.filter { debt in
            let remaining = FinanceDebtService.remainingAmount(for: debt, payments: payments)
            let isDone = debt.isSettled || remaining <= 0.0001
            switch selectedTab {
            case .all:      return !isDone
            case .owedToMe: return !isDone && debt.direction == .owedToMe
            case .iOwe:     return !isDone && debt.direction == .iOwe
            case .settled:  return isDone
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    summaryCard

                    Picker("", selection: $selectedTab) {
                        ForEach(DebtFilterTab.allCases) { tab in
                            Text(tab.title(isEnglish: isEnglish)).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    if filteredDebts.isEmpty {
                        EmptyStateView(
                            title: isEnglish ? "No Debts Here" : "لا توجد ديون في هذا القسم",
                            systemImage: "person.2.crop.square.stack",
                            description: isEnglish
                                ? "Track money owed to you or owed by you, with partial payments and optional account settlement."
                                : "سجّل ما لك عند الناس أو ما عليك مع تتبع الدفعات الجزئية والربط الاختياري بالحساب.",
                            actionTitle: isEnglish ? "Add Debt" : "إضافة دين أو سلفة",
                            action: { showsCreator = true }
                        )
                    } else {
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            ForEach(filteredDebts) { debt in
                                debtRow(debt)
                            }
                        }
                        .appCard()
                    }
                }
                .appScreenContent(maxWidth: 820)
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Debts & Loans" : "الديون والسلف")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsCreator = true
                    } label: {
                        Label(isEnglish ? "Add" : "إضافة", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showsCreator) {
                FinanceDebtEditorSheet(debt: nil)
                    .appSheetPresentation()
            }
            .sheet(item: $selectedDebt) { debt in
                FinanceDebtDetailSheet(debt: debt, hideAmounts: hideAmounts)
                    .appSheetPresentation()
            }
            .confirmationDialog(
                isEnglish ? "Delete Debt Record?" : "حذف سجل الدين؟",
                isPresented: Binding(
                    get: { pendingDeletion != nil },
                    set: { if !$0 { pendingDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { debt in
                Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                    deleteDebt(debt)
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { debt in
                Text(isEnglish
                    ? "“\(debt.personName)” and its payment history will be deleted. You can undo."
                    : "سيُحذف سجل «\(debt.personName)» مع سجل دفعاته. يمكنك التراجع.")
            }
            .financeUndoBanner($undoNotice)
        }
    }

    private var summaryCard: some View {
        let net = summary.netPosition
        let netTint = net >= 0 ? AppColors.emerald : AppColors.crimson

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Net Position" : "صافي الموقف",
                systemImage: "scale.3d",
                tint: netTint
            )

            Text(FinanceAnalyticsEngine.formattedAmountOrMasked(net, hidden: hideAmounts))
                .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(netTint)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isEnglish ? "Owed to Me" : "لي عند الناس")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    Text(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.owedToMeRemaining, hidden: hideAmounts))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.emerald)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColors.emerald.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(isEnglish ? "I Owe" : "عليّ للناس")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    Text(FinanceAnalyticsEngine.formattedAmountOrMasked(summary.iOweRemaining, hidden: hideAmounts))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.crimson)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColors.crimson.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .appCard()
    }

    private func debtRow(_ debt: FinanceDebt) -> some View {
        let remaining = debt.isSettled ? 0 : FinanceDebtService.remainingAmount(for: debt, payments: payments)
        let paid = FinanceDebtService.paidAmount(for: debt, payments: payments)
        let ratio = debt.principal > 0 ? min(1, paid / debt.principal) : 0
        let tint = debt.direction == .owedToMe ? AppColors.emerald : AppColors.crimson

        return Button {
            selectedDebt = debt
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: debt.direction.systemImage)
                        .foregroundStyle(tint)
                        .font(.subheadline.weight(.semibold))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(debt.personName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if debt.isSettled || remaining <= 0.0001 {
                                Text(isEnglish ? "Settled" : "مسدّد")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(AppColors.emerald)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AppColors.emerald.opacity(0.14), in: Capsule())
                            }
                        }

                        HStack(spacing: 5) {
                            Text(debt.direction.title)
                            if let dueDate = debt.dueDate {
                                Text("· " + dueDate.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.current)))
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(FinanceAnalyticsEngine.formattedAmountOrMasked(remaining, hidden: hideAmounts))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(debt.isSettled ? AppColors.secondaryText : tint)
                        if paid > 0 {
                            Text((isEnglish ? "of " : "من ") + FinanceAnalyticsEngine.formattedAmountOrMasked(debt.principal, hidden: hideAmounts))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                }

                if paid > 0 && !debt.isSettled {
                    ProgressBar(fraction: ratio, tint: tint, height: 5)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                selectedDebt = debt
            } label: {
                Label(isEnglish ? "Details & Payments" : "التفاصيل والدفعات", systemImage: "creditcard")
            }
            Button(role: .destructive) {
                pendingDeletion = debt
            } label: {
                Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
            }
        }
    }

    private func deleteDebt(_ debt: FinanceDebt) {
        let snapshot = FinanceDeletionService.deleteDebt(debt, in: context)
        pendingDeletion = nil
        Task { await FinanceDebtService.refreshReminders(in: context) }
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذف «\(snapshot.label)»",
            snapshot: snapshot,
            in: context,
            onRestored: {
                Task { await FinanceDebtService.refreshReminders(in: context) }
            }
        )
    }
}

private struct FinanceDebtEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let debt: FinanceDebt?

    @State private var personName: String
    @State private var direction: FinanceDebtDirection
    @State private var principalText: String
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var notes: String

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(debt: FinanceDebt?) {
        self.debt = debt
        _personName = State(initialValue: debt?.personName ?? "")
        _direction = State(initialValue: debt?.direction ?? .owedToMe)
        _principalText = State(initialValue: {
            guard let principal = debt?.principal else { return "" }
            return principal.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(principal))" : "\(principal)"
        }())
        _hasDueDate = State(initialValue: debt?.dueDate != nil)
        _dueDate = State(initialValue: debt?.dueDate ?? Calendar.gregorian().date(byAdding: .day, value: 14, to: .now) ?? .now)
        _notes = State(initialValue: debt?.notes ?? "")
    }

    private var parsedPrincipal: Double? {
        let val = Double(FinanceQuickEntryParser.convertArabicIndicDigits(principalText))
        guard let val, val.isFinite, val > 0 else { return nil }
        return val
    }

    private var canSave: Bool {
        !personName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && parsedPrincipal != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(isEnglish ? "Direction" : "الاتجاه", selection: $direction) {
                        ForEach(FinanceDebtDirection.allCases) { dir in
                            Text(dir.title).tag(dir)
                        }
                    }
                    .pickerStyle(.segmented)

                    TextField(isEnglish ? "Person Name" : "اسم الشخص", text: $personName)

                    HStack {
                        Text(isEnglish ? "Principal" : "المبلغ الأساسي")
                        Spacer()
                        TextField("0", text: $principalText)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                }

                Section {
                    Toggle(isEnglish ? "Due Date Reminder" : "تاريخ استحقاق وتذكير", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker(isEnglish ? "Due Date" : "تاريخ الاستحقاق", selection: $dueDate, displayedComponents: .date)
                    }
                    TextField(isEnglish ? "Notes (optional)" : "ملاحظات (اختياري)", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(debt == nil
                ? (isEnglish ? "New Debt" : "دين أو سلفة جديدة")
                : (isEnglish ? "Edit Debt" : "تعديل الدين"))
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

    private func save() {
        guard let principal = parsedPrincipal else { return }
        let cleanName = personName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }

        let finalDueDate = hasDueDate ? dueDate : nil
        if let debt {
            debt.personName = cleanName
            debt.direction = direction
            debt.principal = principal
            debt.dueDate = finalDueDate
            debt.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            let newDebt = FinanceDebt(
                personName: cleanName,
                direction: direction,
                principal: principal,
                dueDate: finalDueDate,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            context.insert(newDebt)
        }
        try? context.save()
        Task { await FinanceDebtService.refreshReminders(in: context) }
        dismiss()
    }
}

private struct FinanceDebtDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceDebtPayment.date, order: .reverse) private var allPayments: [FinanceDebtPayment]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let debt: FinanceDebt
    let hideAmounts: Bool

    @State private var paymentAmountText = ""
    @State private var paymentDate = Date.now
    @State private var selectedAccountID: UUID?
    @State private var paymentNotes = ""
    @State private var paymentError: String?
    @State private var showsEditor = false

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var debtPayments: [FinanceDebtPayment] {
        allPayments.filter { $0.debtID == debt.id }
    }

    private var paid: Double {
        FinanceDebtService.paidAmount(for: debt, payments: allPayments)
    }

    private var remaining: Double {
        FinanceDebtService.remainingAmount(for: debt, payments: allPayments)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(isEnglish ? "Person" : "الشخص")
                        Spacer()
                        Text(debt.personName).fontWeight(.semibold)
                    }
                    HStack {
                        Text(isEnglish ? "Type" : "النوع")
                        Spacer()
                        Text(debt.direction.title)
                    }
                    HStack {
                        Text(isEnglish ? "Principal" : "المبلغ الأصلي")
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmountOrMasked(debt.principal, hidden: hideAmounts))
                            .monospacedDigit()
                    }
                    HStack {
                        Text(isEnglish ? "Paid" : "المسدّد")
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmountOrMasked(paid, hidden: hideAmounts))
                            .monospacedDigit()
                            .foregroundStyle(AppColors.emerald)
                    }
                    HStack {
                        Text(isEnglish ? "Remaining" : "المتبقي")
                        Spacer()
                        Text(FinanceAnalyticsEngine.formattedAmountOrMasked(remaining, hidden: hideAmounts))
                            .fontWeight(.bold)
                            .monospacedDigit()
                            .foregroundStyle(remaining > 0 ? AppColors.luminousAmber : AppColors.emerald)
                    }
                    if !debt.notes.isEmpty {
                        Text(debt.notes)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                if !debt.isSettled && remaining > 0.0001 {
                    Section(isEnglish ? "Record Payment" : "تسجيل دفعة سداد") {
                        HStack {
                            Text(isEnglish ? "Amount" : "المبلغ")
                            Spacer()
                            TextField(
                                FinanceAnalyticsEngine.formattedAmount(remaining),
                                text: $paymentAmountText
                            )
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        }

                        DatePicker(isEnglish ? "Date" : "التاريخ", selection: $paymentDate, displayedComponents: .date)

                        Picker(isEnglish ? "Account (optional)" : "الحساب (اختياري)", selection: $selectedAccountID) {
                            Text(isEnglish ? "No Account Change" : "دون تعديل رصيد حساب").tag(UUID?.none)
                            ForEach(accounts.filter { !$0.isArchived }) { account in
                                Text(account.name).tag(UUID?.some(account.id))
                            }
                        }

                        TextField(isEnglish ? "Notes (optional)" : "ملاحظات (اختياري)", text: $paymentNotes)

                        if let paymentError {
                            Text(paymentError)
                                .font(.caption)
                                .foregroundStyle(AppColors.crimson)
                        }

                        Button {
                            recordPayment()
                        } label: {
                            Label(isEnglish ? "Record Payment" : "حفظ الدفعة", systemImage: "checkmark.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(parsedPaymentAmount == nil)
                    }
                }

                if !debtPayments.isEmpty {
                    Section(isEnglish ? "Payment History" : "سجل الدفعات") {
                        ForEach(debtPayments) { payment in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(payment.date.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLocale.current)))
                                        .font(.subheadline)
                                    if !payment.notes.isEmpty {
                                        Text(payment.notes)
                                            .font(.caption2)
                                            .foregroundStyle(AppColors.secondaryText)
                                    }
                                }
                                Spacer()
                                Text(FinanceAnalyticsEngine.formattedAmountOrMasked(payment.amount, hidden: hideAmounts))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(debt.personName)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(isEnglish ? "Edit" : "تعديل") { showsEditor = true }
                }
            }
            .sheet(isPresented: $showsEditor) {
                FinanceDebtEditorSheet(debt: debt)
                    .appSheetPresentation()
            }
        }
    }

    private var parsedPaymentAmount: Double? {
        let val = Double(FinanceQuickEntryParser.convertArabicIndicDigits(paymentAmountText))
        guard let val, val.isFinite, val > 0 else { return nil }
        return val
    }

    private func recordPayment() {
        guard let amount = parsedPaymentAmount else { return }
        do {
            try FinanceDebtService.recordPayment(
                debt: debt,
                amount: amount,
                date: paymentDate,
                accountID: selectedAccountID,
                notes: paymentNotes.trimmingCharacters(in: .whitespacesAndNewlines),
                in: context
            )
            paymentAmountText = ""
            paymentNotes = ""
            paymentError = nil
            Task { await FinanceDebtService.refreshReminders(in: context) }
        } catch {
            paymentError = error.localizedDescription
        }
    }
}
