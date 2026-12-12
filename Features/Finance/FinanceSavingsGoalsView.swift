import SwiftUI
import SwiftData

/// شاشة أهداف الادخار (F6): ربط بحساب ادخار أو تتبع يدوي، نسبة الإنجاز، المتبقي، واقتراح ادخار شهري بسيط (بدون نقاط XP).
struct FinanceSavingsGoalsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme

    @Query(sort: \FinanceSavingsGoal.createdAt, order: .reverse) private var goals: [FinanceSavingsGoal]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]

    let hideAmounts: Bool

    @State private var showsCreator = false
    @State private var editingGoal: FinanceSavingsGoal?
    @State private var pendingDeletion: FinanceSavingsGoal?
    @State private var undoNotice: FinanceUndoNotice?

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(hideAmounts: Bool = false) {
        self.hideAmounts = hideAmounts
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    if goals.isEmpty {
                        EmptyStateView(
                            title: isEnglish ? "No Savings Goals" : "لا توجد أهداف ادخار",
                            systemImage: "banknote",
                            description: isEnglish
                                ? "Set a savings target, link it to a savings account or track progress manually, and see a suggested monthly contribution."
                                : "حدّد هدفاً ادخارياً واربطه بحساب ادخار أو تتبع تقدمك يدوياً مع اقتراح شهري بسيط.",
                            actionTitle: isEnglish ? "Add Savings Goal" : "إضافة هدف ادخار",
                            action: { showsCreator = true }
                        )
                    } else {
                        ForEach(goals) { goal in
                            goalCard(goal)
                        }
                    }
                }
                .appScreenContent(maxWidth: 820)
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Savings Goals" : "أهداف الادخار")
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
                FinanceSavingsGoalEditorSheet(goal: nil)
                    .appSheetPresentation()
            }
            .sheet(item: $editingGoal) { goal in
                FinanceSavingsGoalEditorSheet(goal: goal)
                    .appSheetPresentation()
            }
            .confirmationDialog(
                isEnglish ? "Delete Savings Goal?" : "حذف هدف الادخار؟",
                isPresented: Binding(
                    get: { pendingDeletion != nil },
                    set: { if !$0 { pendingDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { goal in
                Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                    deleteGoal(goal)
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { goal in
                Text(isEnglish
                    ? "“\(goal.title)” will be deleted. You can undo."
                    : "سيُحذف هدف «\(goal.title)». يمكنك التراجع.")
            }
            .financeUndoBanner($undoNotice)
        }
    }

    private func goalCard(_ goal: FinanceSavingsGoal) -> some View {
        let prog = FinanceSavingsGoalService.progress(
            for: goal,
            accounts: accounts,
            transactions: transactions
        )
        let linkedAccount = goal.linkedAccountID.flatMap { id in accounts.first(where: { $0.id == id }) }
        let tint = prog.isCompleted ? AppColors.emerald : theme.colorIdentity.accent

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: prog.isCompleted ? "checkmark.seal.fill" : "target")
                    .foregroundStyle(tint)
                    .font(.subheadline.weight(.bold))

                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)

                    HStack(spacing: 5) {
                        if let linkedAccount {
                            Text(isEnglish ? "Linked: \(linkedAccount.name)" : "مرتبط بـ: \(linkedAccount.name)")
                        } else {
                            Text(isEnglish ? "Manual tracking" : "تتبع يدوي")
                        }
                        if let targetDate = goal.targetDate {
                            Text("· " + targetDate.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLocale.current)))
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                }

                Spacer()

                Text("\(Int(prog.progressPercent.rounded()))٪")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.14), in: Capsule())
            }

            ProgressBar(fraction: min(1, prog.progressPercent / 100.0), tint: tint, height: 7)

            HStack {
                Text(
                    FinanceAnalyticsEngine.formattedAmountOrMasked(prog.currentSaved, hidden: hideAmounts)
                        + " / "
                        + FinanceAnalyticsEngine.formattedAmountOrMasked(prog.targetAmount, hidden: hideAmounts)
                )
                .font(.caption.weight(.semibold).monospacedDigit())

                Spacer()

                if prog.isCompleted {
                    Text(isEnglish ? "Completed" : "مكتمل")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.emerald)
                } else {
                    Text((isEnglish ? "Remaining: " : "المتبقي: ") + FinanceAnalyticsEngine.formattedAmountOrMasked(prog.remaining, hidden: hideAmounts))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
            }

            if let monthly = prog.suggestedMonthlyAmount, !prog.isCompleted {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.caption2)
                        .foregroundStyle(AppColors.brightTeal)
                    Text(isEnglish
                        ? "Suggested monthly saving: \(FinanceAnalyticsEngine.formattedAmountOrMasked(monthly, hidden: hideAmounts))"
                        : "الادخار الشهري المقترح: \(FinanceAnalyticsEngine.formattedAmountOrMasked(monthly, hidden: hideAmounts))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.brightTeal)
                }
            }
        }
        .appCard()
        .contentShape(Rectangle())
        .onTapGesture { editingGoal = goal }
        .contextMenu {
            Button {
                editingGoal = goal
            } label: {
                Label(isEnglish ? "Edit" : "تعديل", systemImage: "pencil")
            }
            Button {
                goal.isCompleted.toggle()
                try? context.save()
            } label: {
                Label(
                    goal.isCompleted ? (isEnglish ? "Mark Active" : "إعادة فتح الهدف") : (isEnglish ? "Mark Completed" : "تعليم كمكتمل"),
                    systemImage: goal.isCompleted ? "arrow.uturn.backward" : "checkmark.circle"
                )
            }
            Button(role: .destructive) {
                pendingDeletion = goal
            } label: {
                Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
            }
        }
    }

    private func deleteGoal(_ goal: FinanceSavingsGoal) {
        let snapshot = FinanceDeletionService.deleteSavingsGoal(goal, in: context)
        pendingDeletion = nil
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذف «\(snapshot.label)»",
            snapshot: snapshot,
            in: context
        )
    }
}

private struct FinanceSavingsGoalEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let goal: FinanceSavingsGoal?

    @State private var title: String
    @State private var targetText: String
    @State private var linkedAccountID: UUID?
    @State private var manualSavedText: String
    @State private var hasTargetDate: Bool
    @State private var targetDate: Date
    @State private var isCompleted: Bool

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(goal: FinanceSavingsGoal?) {
        self.goal = goal
        _title = State(initialValue: goal?.title ?? "")
        _targetText = State(initialValue: {
            guard let target = goal?.targetAmount else { return "" }
            return target.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(target))" : "\(target)"
        }())
        _linkedAccountID = State(initialValue: goal?.linkedAccountID)
        _manualSavedText = State(initialValue: {
            guard let manual = goal?.manualSaved, manual > 0 else { return "" }
            return manual.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(manual))" : "\(manual)"
        }())
        _hasTargetDate = State(initialValue: goal?.targetDate != nil)
        _targetDate = State(initialValue: goal?.targetDate ?? Calendar.gregorian().date(byAdding: .month, value: 6, to: .now) ?? .now)
        _isCompleted = State(initialValue: goal?.isCompleted ?? false)
    }

    private var parsedTarget: Double? {
        let val = Double(FinanceQuickEntryParser.convertArabicIndicDigits(targetText))
        guard let val, val.isFinite, val > 0 else { return nil }
        return val
    }

    private var parsedManualSaved: Double {
        let raw = FinanceQuickEntryParser.convertArabicIndicDigits(manualSavedText)
        guard let val = Double(raw), val.isFinite, val >= 0 else { return 0 }
        return val
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && parsedTarget != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(isEnglish ? "Goal Title" : "عنوان الهدف", text: $title)

                    HStack {
                        Text(isEnglish ? "Target Amount" : "المبلغ المستهدف")
                        Spacer()
                        TextField("0", text: $targetText)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                }

                Section {
                    Picker(isEnglish ? "Tracking Source" : "مصدر التتبع", selection: $linkedAccountID) {
                        Text(isEnglish ? "Manual Amount" : "مبلغ يدوي").tag(UUID?.none)
                        ForEach(accounts.filter { !$0.isArchived }) { acc in
                            Text(acc.name).tag(UUID?.some(acc.id))
                        }
                    }

                    if linkedAccountID == nil {
                        HStack {
                            Text(isEnglish ? "Saved So Far" : "المبلغ المدخر حالياً")
                            Spacer()
                            TextField("0", text: $manualSavedText)
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                        }
                    }
                }

                Section {
                    Toggle(isEnglish ? "Target Date" : "تاريخ مستهدف", isOn: $hasTargetDate)
                    if hasTargetDate {
                        DatePicker(isEnglish ? "Target Date" : "التاريخ المستهدف", selection: $targetDate, displayedComponents: .date)
                    }
                    if goal != nil {
                        Toggle(isEnglish ? "Completed" : "مكتمل", isOn: $isCompleted)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(goal == nil
                ? (isEnglish ? "New Savings Goal" : "هدف ادخار جديد")
                : (isEnglish ? "Edit Savings Goal" : "تعديل هدف الادخار"))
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
        guard let target = parsedTarget else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }

        let finalTargetDate = hasTargetDate ? targetDate : nil
        if let goal {
            goal.title = cleanTitle
            goal.targetAmount = target
            goal.linkedAccountID = linkedAccountID
            goal.manualSaved = linkedAccountID == nil ? parsedManualSaved : 0
            goal.targetDate = finalTargetDate
            goal.isCompleted = isCompleted
        } else {
            let newGoal = FinanceSavingsGoal(
                title: cleanTitle,
                targetAmount: target,
                targetDate: finalTargetDate,
                linkedAccountID: linkedAccountID,
                manualSaved: linkedAccountID == nil ? parsedManualSaved : 0
            )
            context.insert(newGoal)
        }
        try? context.save()
        dismiss()
    }
}
