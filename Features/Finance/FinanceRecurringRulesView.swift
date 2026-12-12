import SwiftUI
import SwiftData

/// شاشة إدارة المعاملات المتكررة (F4): عرض، إضافة، تعديل، إيقاف/تفعيل، حذف مع خيار الإبقاء أو حذف المولّدة، والتراجع.
struct FinanceRecurringRulesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme

    @Query(sort: \FinanceRecurringRule.createdAt, order: .reverse) private var rules: [FinanceRecurringRule]
    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let hideAmounts: Bool

    @State private var showsCreator = false
    @State private var editingRule: FinanceRecurringRule?
    @State private var pendingDeletion: FinanceRecurringRule?
    @State private var undoNotice: FinanceUndoNotice?
    @State private var capNoticeMessage: String?

    private var isEnglish: Bool { AppLanguage.current() == .english }
    private var activeRules: [FinanceRecurringRule] { rules.filter(\.isEnabled) }
    private var pausedRules: [FinanceRecurringRule] { rules.filter { !$0.isEnabled } }

    init(hideAmounts: Bool = false) {
        self.hideAmounts = hideAmounts
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    if let capNoticeMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(AppColors.luminousAmber)
                            Text(capNoticeMessage)
                                .font(.caption)
                                .foregroundStyle(.primary)
                            Spacer()
                            Button {
                                self.capNoticeMessage = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(AppColors.luminousAmber.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if rules.isEmpty {
                        EmptyStateView(
                            title: isEnglish ? "No Recurring Rules" : "لا توجد قواعد متكررة",
                            systemImage: "repeat.circle",
                            description: isEnglish
                                ? "Automate regular income, expenses, or transfers on a daily, weekly, monthly, or yearly schedule."
                                : "أضف قاعدة لتوليد الدخل أو المصروفات أو التحويلات المتكررة يومياً أو أسبوعياً أو شهرياً أو سنوياً.",
                            actionTitle: isEnglish ? "Add Recurring Rule" : "إضافة قاعدة متكررة",
                            action: { showsCreator = true }
                        )
                    } else {
                        if !activeRules.isEmpty {
                            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                                SectionHeader(
                                    title: isEnglish ? "Active Rules" : "القواعد النشطة",
                                    systemImage: "repeat.circle.fill",
                                    tint: theme.colorIdentity.accent,
                                    count: activeRules.count
                                )
                                ForEach(activeRules) { rule in
                                    ruleRow(rule)
                                }
                            }
                            .appCard()
                        }

                        if !pausedRules.isEmpty {
                            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                                SectionHeader(
                                    title: isEnglish ? "Paused" : "متوقفة مؤقتاً",
                                    systemImage: "pause.circle.fill",
                                    tint: AppColors.secondaryText,
                                    count: pausedRules.count
                                )
                                ForEach(pausedRules) { rule in
                                    ruleRow(rule)
                                }
                            }
                            .appCard()
                        }
                    }
                }
                .appScreenContent(maxWidth: 820)
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Recurring Transactions" : "المعاملات المتكررة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if !activeRules.isEmpty {
                        Button {
                            runCatchUp()
                        } label: {
                            Label(isEnglish ? "Run Due Now" : "توليد المستحق", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    Button {
                        showsCreator = true
                    } label: {
                        Label(isEnglish ? "Add" : "إضافة", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showsCreator) {
                FinanceRecurringRuleEditorSheet(rule: nil)
                    .appSheetPresentation()
            }
            .sheet(item: $editingRule) { rule in
                FinanceRecurringRuleEditorSheet(rule: rule)
                    .appSheetPresentation()
            }
            .confirmationDialog(
                isEnglish ? "Delete Recurring Rule?" : "حذف القاعدة المتكررة؟",
                isPresented: Binding(
                    get: { pendingDeletion != nil },
                    set: { if !$0 { pendingDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { rule in
                Button(isEnglish ? "Delete Rule Only (Keep Past)" : "حذف القاعدة والإبقاء على المعاملات السابقة") {
                    deleteRule(rule, deleteGenerated: false)
                }
                Button(isEnglish ? "Delete Rule & Generated Transactions" : "حذف القاعدة وكل المعاملات المولّدة منها", role: .destructive) {
                    deleteRule(rule, deleteGenerated: true)
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { rule in
                Text(isEnglish
                    ? "Choose whether to keep or remove transactions previously generated by “\(rule.title)”."
                    : "اختر الإبقاء على المعاملات التي وُلّدت سابقاً من «\(rule.title)» أو حذفها مع القاعدة.")
            }
            .financeUndoBanner($undoNotice)
        }
    }

    private func ruleRow(_ rule: FinanceRecurringRule) -> some View {
        let tint: Color = switch rule.type {
        case .income: AppColors.emerald
        case .expense: AppColors.crimson
        case .transfer: AppColors.electricIndigo
        }
        let cat = rule.categoryID.flatMap { id in categories.first(where: { $0.id == id }) }
        let acc = rule.accountID.flatMap { id in accounts.first(where: { $0.id == id }) }
        let nextDate = FinanceRecurringService.nextScheduledDate(for: rule)

        return HStack(spacing: 10) {
            Button {
                editingRule = rule
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: cat?.icon ?? rule.type.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(rule.isEnabled ? tint : AppColors.secondaryText)
                        .frame(width: 34, height: 34)
                        .background((rule.isEnabled ? tint : AppColors.secondaryText).opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(rule.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if rule.requiresConfirmation {
                                Text(isEnglish ? "Expected" : "يتطلب تأكيد")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.luminousAmber)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                            }
                        }

                        HStack(spacing: 5) {
                            Text(rule.frequency.title)
                            if let acc { Text("· \(acc.name)") }
                            if let nextDate {
                                Text("· " + (isEnglish ? "Next: " : "القادم: ") + nextDate.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.current)))
                            } else if !rule.isEnabled {
                                Text("· " + (isEnglish ? "Paused" : "متوقف"))
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text(FinanceAnalyticsEngine.formattedAmountOrMasked(rule.amount, hidden: hideAmounts))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(rule.isEnabled ? tint : AppColors.secondaryText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    editingRule = rule
                } label: {
                    Label(isEnglish ? "Edit" : "تعديل", systemImage: "pencil")
                }

                Button {
                    rule.isEnabled.toggle()
                    try? context.save()
                } label: {
                    Label(
                        rule.isEnabled ? (isEnglish ? "Pause" : "إيقاف مؤقت") : (isEnglish ? "Resume" : "استئناف"),
                        systemImage: rule.isEnabled ? "pause.circle" : "play.circle"
                    )
                }

                Button(role: .destructive) {
                    pendingDeletion = rule
                } label: {
                    Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(AppColors.secondaryText)
                    .padding(4)
            }
        }
        .padding(.vertical, 4)
    }

    private func runCatchUp() {
        let report = FinanceRecurringService.generateDueTransactions(in: context)
        if report.wasCapped {
            let names = report.cappedRuleTitles.joined(separator: "، ")
            capNoticeMessage = isEnglish
                ? "Generated up to \(FinanceRecurringService.maxCatchUpPerRule) catch-up transactions per rule (\(names)). Run again if more remain."
                : "تم توليد الحد الأقصى (\(FinanceRecurringService.maxCatchUpPerRule) معاملات لكل قاعدة) لـ: \(names)."
        } else if report.generatedCount > 0 {
            undoNotice = FinanceUndoNotice(
                message: isEnglish
                    ? "Generated \(report.generatedCount) due transaction(s)"
                    : "تم توليد \(report.generatedCount) معاملة مستحقة",
                undo: {}
            )
        }
    }

    private func deleteRule(_ rule: FinanceRecurringRule, deleteGenerated: Bool) {
        let snapshot = FinanceDeletionService.deleteRecurringRule(
            rule,
            deleteGeneratedTransactions: deleteGenerated,
            in: context
        )
        pendingDeletion = nil
        undoNotice = makeFinanceUndoNotice(
            message: isEnglish ? "Deleted “\(snapshot.label)”" : "حُذفت «\(snapshot.label)»",
            snapshot: snapshot,
            in: context
        )
    }
}

private struct FinanceRecurringRuleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let rule: FinanceRecurringRule?

    @State private var title: String
    @State private var amountText: String
    @State private var type: FinanceTransactionType
    @State private var categoryID: UUID?
    @State private var accountID: UUID?
    @State private var targetAccountID: UUID?
    @State private var frequency: FinanceRecurringFrequency
    @State private var startDate: Date
    @State private var hasEndDate: Bool
    @State private var endDate: Date
    @State private var requiresConfirmation: Bool

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(rule: FinanceRecurringRule?) {
        self.rule = rule
        _title = State(initialValue: rule?.title ?? "")
        _amountText = State(initialValue: {
            guard let amount = rule?.amount else { return "" }
            return amount.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(amount))" : "\(amount)"
        }())
        _type = State(initialValue: rule?.type ?? .expense)
        _categoryID = State(initialValue: rule?.categoryID)
        _accountID = State(initialValue: rule?.accountID)
        _targetAccountID = State(initialValue: rule?.targetAccountID)
        _frequency = State(initialValue: rule?.frequency ?? .monthly)
        _startDate = State(initialValue: rule?.startDate ?? .now)
        _hasEndDate = State(initialValue: rule?.endDate != nil)
        _endDate = State(initialValue: rule?.endDate ?? Calendar.gregorian().date(byAdding: .year, value: 1, to: .now) ?? .now)
        _requiresConfirmation = State(initialValue: rule?.requiresConfirmation ?? false)
    }

    private var activeAccounts: [FinanceAccount] {
        accounts.filter { !$0.isArchived }
    }

    private var parsedAmount: Double? {
        let val = Double(FinanceQuickEntryParser.convertArabicIndicDigits(amountText))
        guard let val, val.isFinite, val > 0 else { return nil }
        return val
    }

    private var canSave: Bool {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, parsedAmount != nil else { return false }
        if type == .transfer {
            return accountID != nil && targetAccountID != nil && accountID != targetAccountID
        }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(isEnglish ? "Type" : "النوع", selection: $type) {
                        ForEach(FinanceTransactionType.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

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
                }

                Section {
                    if type != .transfer {
                        Picker(isEnglish ? "Category" : "التصنيف", selection: $categoryID) {
                            Text(isEnglish ? "Uncategorized" : "غير مصنّف").tag(UUID?.none)
                            ForEach(categories.filter { $0.kind == type && !$0.isUncategorized }) { cat in
                                Label(cat.displayName, systemImage: cat.icon).tag(UUID?.some(cat.id))
                            }
                        }
                    }

                    Picker(
                        type == .transfer ? (isEnglish ? "From Account" : "من حساب") : (isEnglish ? "Account" : "الحساب"),
                        selection: $accountID
                    ) {
                        Text(isEnglish ? "None" : "بدون").tag(UUID?.none)
                        ForEach(activeAccounts) { acc in
                            Text(acc.name).tag(UUID?.some(acc.id))
                        }
                    }

                    if type == .transfer {
                        Picker(isEnglish ? "To Account" : "إلى حساب", selection: $targetAccountID) {
                            Text(isEnglish ? "Select Account" : "اختر حساباً").tag(UUID?.none)
                            ForEach(activeAccounts.filter { $0.id != accountID }) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }
                    }
                }

                Section {
                    Picker(isEnglish ? "Frequency" : "التكرار", selection: $frequency) {
                        ForEach(FinanceRecurringFrequency.allCases) { freq in
                            Label(freq.title, systemImage: freq.systemImage).tag(freq)
                        }
                    }

                    DatePicker(isEnglish ? "Start Date" : "تاريخ البداية", selection: $startDate, displayedComponents: .date)

                    Toggle(isEnglish ? "Set End Date" : "تحديد تاريخ انتهاء", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker(isEnglish ? "End Date" : "تاريخ الانتهاء", selection: $endDate, in: startDate..., displayedComponents: .date)
                    }

                    Toggle(isEnglish ? "Require Confirmation" : "تتطلب تأكيداً يدوياً", isOn: $requiresConfirmation)
                } footer: {
                    Text(isEnglish
                        ? "When confirmation is enabled, generated transactions start as Expected until you confirm them."
                        : "عند تفعيل التأكيد اليدوي، تُنشأ المعاملة بحالة «متوقعة» ولا تدخل في الأرصدة إلا بعد تأكيدها.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(rule == nil
                ? (isEnglish ? "New Recurring Rule" : "قاعدة متكررة جديدة")
                : (isEnglish ? "Edit Recurring Rule" : "تعديل القاعدة المتكررة"))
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
        guard let amount = parsedAmount else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }

        let anchorDay = max(1, Calendar.gregorian().component(.day, from: startDate))
        let resolvedEndDate = hasEndDate ? max(startDate, endDate) : nil

        if let rule {
            rule.title = cleanTitle
            rule.amount = amount
            rule.type = type
            rule.categoryID = type == .transfer ? nil : categoryID
            rule.accountID = accountID
            rule.targetAccountID = type == .transfer ? targetAccountID : nil
            rule.frequency = frequency
            rule.anchorDay = anchorDay
            rule.startDate = startDate
            rule.endDate = resolvedEndDate
            rule.requiresConfirmation = requiresConfirmation
        } else {
            let newRule = FinanceRecurringRule(
                title: cleanTitle,
                amount: amount,
                type: type,
                categoryID: type == .transfer ? nil : categoryID,
                accountID: accountID,
                targetAccountID: type == .transfer ? targetAccountID : nil,
                frequency: frequency,
                anchorDay: anchorDay,
                startDate: startDate,
                endDate: resolvedEndDate,
                requiresConfirmation: requiresConfirmation
            )
            context.insert(newRule)
        }

        try? context.save()
        _ = FinanceRecurringService.generateDueTransactions(in: context)
        dismiss()
    }
}
