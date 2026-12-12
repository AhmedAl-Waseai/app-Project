import SwiftUI
import SwiftData

/// محرر كامل لتسجيل وتعديل الدخل (بما في ذلك الدخل المتغير اليومي) أو المصروف أو التحويل بين الحسابات.
struct FinanceTransactionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var rules: [FinanceCategorizationRule]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    let initialType: FinanceTransactionType
    let editingTransaction: FinanceTransaction?
    /// يُستدعى بعد الحذف حتى تعرض الشاشة المستضيفة شريط التراجع.
    let onDeleted: (DeletedFinanceSnapshot) -> Void

    @State private var type: FinanceTransactionType
    @State private var status: FinanceConfirmationStatus
    @State private var amountText: String
    @State private var isShowingDeleteConfirmation = false
    @State private var title: String
    @State private var notes: String
    @State private var date: Date
    @State private var categoryID: UUID?
    @State private var subcategoryName: String
    @State private var accountID: UUID?
    @State private var targetAccountID: UUID?
    @State private var workType: String
    @State private var jobsCountText: String
    @State private var hoursWorkedText: String
    @State private var userSelectedCategory = false
    @State private var suggestedCategory: CategorySuggestion?
    @State private var isSaving = false
    @State private var cachedCategories: [FinanceCategorySnapshot] = []
    @State private var cachedRules: [FinanceRuleSnapshot] = []
    @State private var cachedPastTxs: [FinanceTransactionSnapshot] = []
    @State private var suggestionTask: Task<Void, Never>?

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(
        initialType: FinanceTransactionType = .expense,
        editingTransaction: FinanceTransaction? = nil,
        onDeleted: @escaping (DeletedFinanceSnapshot) -> Void
    ) {
        self.initialType = editingTransaction?.type ?? initialType
        self.editingTransaction = editingTransaction
        self.onDeleted = onDeleted

        _type = State(initialValue: editingTransaction?.type ?? initialType)
        _status = State(initialValue: editingTransaction?.status ?? .confirmed)
        _amountText = State(initialValue: editingTransaction.map {
            $0.amount.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int($0.amount))" : "\($0.amount)"
        } ?? "")
        _title = State(initialValue: editingTransaction?.title ?? "")
        _notes = State(initialValue: editingTransaction?.notes ?? "")
        _date = State(initialValue: editingTransaction?.date ?? .now)
        _categoryID = State(initialValue: editingTransaction?.categoryID)
        _subcategoryName = State(initialValue: editingTransaction?.subcategoryName ?? "")
        _accountID = State(initialValue: editingTransaction?.accountID)
        _targetAccountID = State(initialValue: editingTransaction?.targetAccountID)
        _workType = State(initialValue: editingTransaction?.workType ?? "")
        _jobsCountText = State(initialValue: editingTransaction?.jobsCount.map(String.init) ?? "")
        _hoursWorkedText = State(initialValue: editingTransaction?.hoursWorked.map { "\($0)" } ?? "")
        _userSelectedCategory = State(initialValue: editingTransaction != nil)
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

                    HStack {
                        Text(isEnglish ? "Amount" : "المبلغ")
                        Spacer()
                        TextField("0", text: $amountText)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 160)
                    }

                    TextField(
                        type == .income
                            ? (isEnglish ? "Description or work activity" : "الوصف أو نشاط العمل")
                            : (isEnglish ? "Description (e.g., Petrol, Lunch)" : "الوصف (مثل: بنزين، غداء، إيجار)"),
                        text: $title
                    )

                    DatePicker(isEnglish ? "Date" : "التاريخ", selection: $date, displayedComponents: .date)
                }

                if type == .income {
                    Section {
                        Picker(isEnglish ? "Confirmation" : "حالة الدخل", selection: $status) {
                            ForEach(FinanceConfirmationStatus.allCases) { s in
                                Text(s.title).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)

                        TextField(isEnglish ? "Work type or source (optional)" : "نوع العمل أو مصدر الدخل (اختياري)", text: $workType)

                        HStack {
                            Text(isEnglish ? "Completed jobs (optional)" : "عدد الأعمال المنجزة (اختياري)")
                            Spacer()
                            TextField("0", text: $jobsCountText)
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .frame(maxWidth: 90)
                        }

                        HStack {
                            Text(isEnglish ? "Hours worked (optional)" : "ساعات العمل (اختياري)")
                            Spacer()
                            TextField("0", text: $hoursWorkedText)
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .frame(maxWidth: 90)
                        }
                    } header: {
                        Text(isEnglish ? "Income Details" : "تفاصيل الدخل والعمل")
                    } footer: {
                        Text(isEnglish
                            ? "Only Confirmed income is counted as money received."
                            : "يُحتسب الدخل المؤكد فقط كأموال مستلمة فعلاً في الملخص الشهري.")
                    }
                }

                if type != .transfer {
                    Section {
                        let matchingCats = categories.filter { $0.kind == type }
                        Picker(isEnglish ? "Category" : "التصنيف", selection: Binding(
                            get: { categoryID },
                            set: { newVal in
                                userSelectedCategory = true
                                categoryID = newVal
                            }
                        )) {
                            ForEach(matchingCats) { cat in
                                Label(cat.displayName, systemImage: cat.icon).tag(UUID?.some(cat.id))
                            }
                        }

                        if let sug = suggestedCategory, !userSelectedCategory {
                            HStack(spacing: 6) {
                                Image(systemName: sug.needsUserReview ? "questionmark.circle" : "sparkles")
                                    .foregroundStyle(sug.needsUserReview ? AppColors.luminousAmber : AppColors.financeSage)
                                Text(sug.needsUserReview
                                    ? (isEnglish ? "Low confidence — confirm or choose a category." : "ثقة منخفضة — يُنصح بمراجعة التصنيف قبل الحفظ.")
                                    : (isEnglish ? "Suggested: \(sug.categoryName)" : "اقتراح ذكي: \(sug.categoryName)"))
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }

                        TextField(isEnglish ? "Subcategory (optional)" : "تصنيف فرعي (اختياري)", text: $subcategoryName)
                    } header: {
                        Text(isEnglish ? "Category" : "التصنيف")
                    }
                }

                Section {
                    Picker(type == .transfer ? (isEnglish ? "From Account" : "من حساب") : (isEnglish ? "Account" : "الحساب"), selection: $accountID) {
                        ForEach(accounts.filter { !$0.isArchived }) { acc in
                            Text(acc.name).tag(UUID?.some(acc.id))
                        }
                    }

                    if type == .transfer {
                        Picker(isEnglish ? "To Account" : "إلى حساب", selection: $targetAccountID) {
                            ForEach(accounts.filter { !$0.isArchived && $0.id != accountID }) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }
                    }

                    TextField(isEnglish ? "Notes (optional)" : "ملاحظات (اختياري)", text: $notes, axis: .vertical)
                        .lineLimit(1...4)
                } footer: {
                    if type == .transfer {
                        Text(isEnglish
                            ? "Transfers between your own accounts are never counted as income or expenses."
                            : "التحويلات بين حساباتك الشخصية لا تُحسب كدخل أو مصروف.")
                    }
                }

                if editingTransaction != nil {
                    Section {
                        Button(isEnglish ? "Delete Transaction" : "حذف المعاملة", role: .destructive) {
                            isShowingDeleteConfirmation = true
                        }
                    } footer: {
                        Text(isEnglish
                            ? "You can undo the deletion right after it happens."
                            : "يمكنك التراجع عن الحذف مباشرةً بعد حدوثه.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(editingTransaction == nil
                ? (type == .income ? (isEnglish ? "Add Income" : "إضافة دخل") : (type == .transfer ? (isEnglish ? "Transfer" : "تحويل") : (isEnglish ? "Add Expense" : "إضافة مصروف")))
                : (isEnglish ? "Edit Transaction" : "تعديل المعاملة"))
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
                        .tint(AppColors.financeSage)
                        .disabled(!canSave || isSaving)
                }
            }
            .onAppear {
                FinanceStoreService.ensureDefaultsSeeded(in: context)
                refreshSnapshotsIfNeeded()
                if accountID == nil { accountID = accounts.first?.id }
                if targetAccountID == nil { targetAccountID = accounts.dropFirst().first?.id }
                if categoryID == nil && type != .transfer {
                    updateSuggestion()
                }
            }
            .onChange(of: title) { _, newTitle in
                if !userSelectedCategory && type != .transfer {
                    scheduleSuggestion(for: newTitle, transactionType: type)
                }
            }
            .onChange(of: type) { _, newType in
                if !userSelectedCategory && newType != .transfer {
                    scheduleSuggestion(for: title, transactionType: newType)
                }
            }
            .onDisappear {
                suggestionTask?.cancel()
            }
            .confirmationDialog(
                isEnglish ? "Delete Transaction?" : "حذف المعاملة؟",
                isPresented: $isShowingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                    deleteEditingTransaction()
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: {
                Text(isEnglish
                    ? "The transaction will be deleted. You can undo right after."
                    : "ستُحذف المعاملة. يمكنك التراجع مباشرةً بعد الحذف.")
            }
        }
    }

    private var canSave: Bool {
        let converted = FinanceQuickEntryParser.convertArabicIndicDigits(amountText)
        guard let val = Double(converted), val > 0 else { return false }
        if type == .transfer {
            return accountID != nil && targetAccountID != nil && accountID != targetAccountID
        }
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !workType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func refreshSnapshotsIfNeeded() {
        if cachedCategories.isEmpty && !categories.isEmpty {
            cachedCategories = categories.map(\.snapshot)
        }
        if cachedRules.isEmpty && !rules.isEmpty {
            cachedRules = rules.map(\.snapshot)
        }
        if cachedPastTxs.isEmpty && !transactions.isEmpty {
            cachedPastTxs = transactions.prefix(100).map(\.snapshot)
        }
    }

    private func scheduleSuggestion(for text: String, transactionType: FinanceTransactionType) {
        suggestionTask?.cancel()
        refreshSnapshotsIfNeeded()
        let cats = cachedCategories
        let rules = cachedRules
        let past = cachedPastTxs

        suggestionTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(180))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            let sug = await Task.detached(priority: .userInitiated) {
                FinanceCategorizationEngine.suggestCategory(
                    description: text,
                    type: transactionType,
                    categories: cats,
                    learnedRules: rules,
                    pastTransactions: past
                )
            }.value
            guard !Task.isCancelled, title == text, type == transactionType, !userSelectedCategory else { return }
            suggestedCategory = sug
            categoryID = sug.categoryID
        }
    }

    private func updateSuggestion() {
        refreshSnapshotsIfNeeded()
        let sug = FinanceCategorizationEngine.suggestCategory(
            description: title,
            type: type,
            categories: cachedCategories,
            learnedRules: cachedRules,
            pastTransactions: cachedPastTxs
        )
        suggestedCategory = sug
        categoryID = sug.categoryID
    }

    private func deleteEditingTransaction() {
        guard let editingTransaction else { return }
        let snapshot = FinanceDeletionService.deleteTransaction(editingTransaction, in: context)
        Task { await FinanceObligationReminder.refresh(in: context) }
        onDeleted(snapshot)
        dismiss()
    }

    private func save() {
        guard !isSaving else { return }
        suggestionTask?.cancel()
        let convertedAmt = FinanceQuickEntryParser.convertArabicIndicDigits(amountText)
        guard let amount = Double(convertedAmt), amount > 0 else { return }
        isSaving = true

        let jobs = Int(FinanceQuickEntryParser.convertArabicIndicDigits(jobsCountText))
        let hours = Double(FinanceQuickEntryParser.convertArabicIndicDigits(hoursWorkedText))
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? (workType.isEmpty ? type.title : workType) : cleanTitle
        let dayKey = DayKey(date: date, timeZone: Calendar.gregorian().timeZone).rawValue

        if let tx = editingTransaction {
            tx.type = type
            tx.status = type == .income ? status : .confirmed
            tx.amount = amount
            tx.date = date
            tx.dayKey = dayKey
            tx.title = finalTitle
            tx.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            tx.categoryID = type == .transfer ? nil : categoryID
            tx.subcategoryName = subcategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            tx.accountID = accountID
            tx.targetAccountID = type == .transfer ? targetAccountID : nil
            tx.workType = workType.trimmingCharacters(in: .whitespacesAndNewlines)
            tx.jobsCount = jobs
            tx.hoursWorked = hours
            tx.updatedAt = .now
        } else {
            let tx = FinanceTransaction(
                type: type,
                status: type == .income ? status : .confirmed,
                amount: amount,
                date: date,
                dayKey: dayKey,
                title: finalTitle,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                categoryID: type == .transfer ? nil : categoryID,
                subcategoryName: subcategoryName.trimmingCharacters(in: .whitespacesAndNewlines),
                accountID: accountID,
                targetAccountID: type == .transfer ? targetAccountID : nil,
                workType: workType.trimmingCharacters(in: .whitespacesAndNewlines),
                jobsCount: jobs,
                hoursWorked: hours,
                wasAutoCategorized: !userSelectedCategory
            )
            context.insert(tx)
        }

        if let chosenCat = categoryID, type != .transfer {
            let cat = categories.first(where: { $0.id == chosenCat })
            if cat?.isUncategorized == false {
                FinanceStoreService.learnCategoryCorrection(
                    description: finalTitle,
                    chosenCategoryID: chosenCat,
                    type: type,
                    in: context
                )
            }
        }

        try? context.save()
        dismiss()
    }
}
