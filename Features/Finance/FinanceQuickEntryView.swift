import SwiftUI
import SwiftData

/// شاشة الإدخال الذكي السريع: يكتب المستخدم مثل «بنزين 5000» أو «استلمت 15000 من عمل حر»
/// ويراجع التفاصيل المستخرجة والتصنيف المقترح قبل الحفظ.
struct FinanceQuickEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var rules: [FinanceCategorizationRule]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    var initialText: String = ""

    @State private var inputText = ""
    @State private var confirmedType: FinanceTransactionType = .expense
    @State private var amountText = ""
    @State private var titleText = ""
    @State private var selectedCategoryID: UUID?
    @State private var selectedAccountID: UUID?
    @State private var targetAccountID: UUID?
    @State private var workTypeText = ""
    @State private var date: Date = .now
    @State private var hasUserOverriddenType = false
    @State private var hasUserOverriddenCategory = false
    @State private var isSaving = false

    @State private var cachedCategories: [FinanceCategorySnapshot] = []
    @State private var cachedRules: [FinanceRuleSnapshot] = []
    @State private var cachedPastTxs: [FinanceTransactionSnapshot] = []
    @State private var latestParsed: ParsedQuickTransaction?
    @State private var parseTask: Task<Void, Never>?

    private var isEnglish: Bool { AppLanguage.current() == .english }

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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(
                        isEnglish ? "e.g., Petrol 5000 or Received 15000 from freelance" : "مثال: بنزين 5000 أو استلمت 15000 من عمل حر",
                        text: $inputText,
                        axis: .vertical
                    )
                    .font(.title3.weight(.medium))
                    .lineLimit(1...3)
                } header: {
                    Text(isEnglish ? "Smart Quick Entry" : "الإدخال الذكي السريع")
                } footer: {
                    Text(isEnglish
                        ? "Supports Arabic & English descriptions and Arabic-Indic digits."
                        : "يدعم العربية والإنجليزية والأرقام العربية والهندية، ويقترح التصنيف محلياً دون إنترنت.")
                }

                if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        Picker(isEnglish ? "Type" : "النوع", selection: Binding(
                            get: { confirmedType },
                            set: { newVal in
                                hasUserOverriddenType = true
                                confirmedType = newVal
                                if !hasUserOverriddenCategory {
                                    applyCategorySuggestion(
                                        for: titleText.isEmpty ? inputText : titleText,
                                        type: newVal
                                    )
                                }
                            }
                        )) {
                            ForEach(FinanceTransactionType.allCases) { type in
                                Text(type.title).tag(type)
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

                        if (latestParsed?.needsAmount ?? true) && amountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Label(
                                isEnglish ? "Amount is missing — please enter the amount." : "المبلغ غير واضح — أدخل المبلغ قبل الحفظ.",
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(AppColors.luminousAmber)
                        }

                        TextField(isEnglish ? "Description" : "الوصف", text: $titleText)

                        if confirmedType == .income {
                            TextField(isEnglish ? "Income source / Work type" : "مصدر الدخل / نوع العمل", text: $workTypeText)
                        }

                        DatePicker(isEnglish ? "Date" : "التاريخ", selection: $date, displayedComponents: .date)
                    } header: {
                        Text(isEnglish ? "Review & Confirm Details" : "مراجعة التفاصيل وتأكيدها")
                    }

                    if confirmedType != .transfer {
                        Section {
                            let matchingCats = categories.filter { $0.kind == confirmedType }
                            Picker(isEnglish ? "Category" : "التصنيف", selection: Binding(
                                get: { selectedCategoryID },
                                set: { newID in
                                    hasUserOverriddenCategory = true
                                    selectedCategoryID = newID
                                }
                            )) {
                                ForEach(matchingCats) { cat in
                                    Label(cat.displayName, systemImage: cat.icon).tag(UUID?.some(cat.id))
                                }
                            }

                            suggestionBadge
                        } header: {
                            Text(isEnglish ? "Suggested Category" : "التصنيف المقترح")
                        }
                    }

                    Section {
                        Picker(confirmedType == .transfer ? (isEnglish ? "From Account" : "من حساب") : (isEnglish ? "Account" : "الحساب"), selection: $selectedAccountID) {
                            ForEach(accounts.filter { !$0.isArchived }) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }

                        if confirmedType == .transfer {
                            Picker(isEnglish ? "To Account" : "إلى حساب", selection: $targetAccountID) {
                                ForEach(accounts.filter { !$0.isArchived && $0.id != selectedAccountID }) { acc in
                                    Text(acc.name).tag(UUID?.some(acc.id))
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isEnglish ? "Quick Transaction" : "إضافة سريعة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Save" : "حفظ") { saveTransaction() }
                        .buttonStyle(.borderedProminent)
                        .tint(AppColors.financeSage)
                        .disabled(!canSave || isSaving)
                }
            }
            .onAppear {
                FinanceStoreService.ensureDefaultsSeeded(in: context)
                refreshSnapshotsIfNeeded()
                if !initialText.isEmpty {
                    inputText = initialText
                }
                if selectedAccountID == nil {
                    selectedAccountID = accounts.first?.id
                }
                if targetAccountID == nil {
                    targetAccountID = accounts.dropFirst().first?.id
                }
                runImmediateParse()
            }
            .onChange(of: inputText) { _, newText in
                scheduleParse(for: newText)
            }
            .onDisappear {
                parseTask?.cancel()
            }
        }
    }

    @ViewBuilder
    private var suggestionBadge: some View {
        let sug = latestParsed?.categorySuggestion
        HStack(spacing: 8) {
            Image(systemName: (sug?.needsUserReview ?? true) ? "questionmark.circle.fill" : "sparkles")
                .foregroundStyle((sug?.needsUserReview ?? true) ? AppColors.luminousAmber : AppColors.financeSage)

            Text((sug?.needsUserReview ?? true)
                ? (isEnglish ? "Low confidence — please confirm or keep in Uncategorized." : "ثقة منخفضة — اختر التصنيف المناسب أو اتركه في «غير مصنّف».")
                : ((sug?.isLearnedRule ?? false)
                    ? (isEnglish ? "Matched your past preference." : "مطابق لاختيارك الشخصي السابق.")
                    : (isEnglish ? "Auto-suggested from description." : "مقترح تلقائياً من الوصف.")))
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
        }
    }

    private var canSave: Bool {
        let normalizedAmt = FinanceQuickEntryParser.convertArabicIndicDigits(amountText)
        if let val = Double(normalizedAmt), val > 0 {
            if confirmedType == .transfer {
                return selectedAccountID != nil && targetAccountID != nil && selectedAccountID != targetAccountID
            }
            return !titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let fallbackAmount = FinanceQuickEntryParser.convertArabicIndicDigits(trimmed)
        return fallbackAmount.contains(where: \.isNumber)
    }

    private func scheduleParse(for text: String) {
        parseTask?.cancel()
        refreshSnapshotsIfNeeded()
        let cats = cachedCategories
        let rules = cachedRules
        let past = cachedPastTxs
        let targetDate = date

        parseTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(180))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }

            let result = await Task.detached(priority: .userInitiated) {
                FinanceQuickEntryParser.parse(
                    text,
                    categories: cats,
                    learnedRules: rules,
                    pastTransactions: past,
                    now: targetDate
                )
            }.value

            guard !Task.isCancelled, inputText == text else { return }
            applyParsedResult(result)
        }
    }

    private func runImmediateParse() {
        refreshSnapshotsIfNeeded()
        let result = FinanceQuickEntryParser.parse(
            inputText,
            categories: cachedCategories,
            learnedRules: cachedRules,
            pastTransactions: cachedPastTxs,
            now: date
        )
        applyParsedResult(result)
    }

    private func applyParsedResult(_ p: ParsedQuickTransaction) {
        latestParsed = p
        if !hasUserOverriddenType, let t = p.type {
            confirmedType = t
        }
        if let amt = p.amount {
            amountText = amt.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(amt))" : "\(amt)"
        }
        if !p.cleanTitle.isEmpty {
            titleText = p.cleanTitle
        }
        if confirmedType == .income && !p.suggestedWorkType.isEmpty {
            workTypeText = p.suggestedWorkType
        }
        if !hasUserOverriddenCategory {
            if confirmedType == p.type || p.type == nil {
                selectedCategoryID = p.categorySuggestion.categoryID
            } else {
                applyCategorySuggestion(for: p.cleanTitle.isEmpty ? p.rawText : p.cleanTitle, type: confirmedType)
            }
        }
    }

    private func applyCategorySuggestion(for description: String, type: FinanceTransactionType) {
        refreshSnapshotsIfNeeded()
        let sug = FinanceCategorizationEngine.suggestCategory(
            description: description,
            type: type,
            categories: cachedCategories,
            learnedRules: cachedRules,
            pastTransactions: cachedPastTxs
        )
        selectedCategoryID = sug.categoryID
    }

    private func saveTransaction() {
        guard !isSaving else { return }
        parseTask?.cancel()

        let trimmedInput = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedInput.isEmpty && latestParsed?.rawText != trimmedInput {
            runImmediateParse()
        }

        let normalizedAmt = FinanceQuickEntryParser.convertArabicIndicDigits(amountText)
        guard let amount = Double(normalizedAmt), amount > 0 else { return }
        if confirmedType == .transfer {
            guard selectedAccountID != nil, targetAccountID != nil, selectedAccountID != targetAccountID else { return }
        }

        isSaving = true
        let cleanTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? confirmedType.title : cleanTitle
        let tx = FinanceTransaction(
            type: confirmedType,
            status: .confirmed,
            amount: amount,
            date: date,
            title: finalTitle,
            categoryID: confirmedType == .transfer ? nil : selectedCategoryID,
            accountID: selectedAccountID,
            targetAccountID: confirmedType == .transfer ? targetAccountID : nil,
            workType: workTypeText.trimmingCharacters(in: .whitespacesAndNewlines),
            wasAutoCategorized: !hasUserOverriddenCategory
        )
        context.insert(tx)

        if let chosenCat = selectedCategoryID, confirmedType != .transfer {
            let cat = categories.first(where: { $0.id == chosenCat })
            if cat?.isUncategorized == false {
                FinanceStoreService.learnCategoryCorrection(
                    description: finalTitle,
                    chosenCategoryID: chosenCat,
                    type: confirmedType,
                    in: context
                )
            }
        }

        try? context.save()
        dismiss()
    }
}
