import SwiftUI
import SwiftData

/// شاشة الإدخال الذكي السريع: يكتب المستخدم مثل «بنزين 5000» أو «استلمت 15000 من عمل حر»
/// ويراجع التفاصيل المستخرجة والتصنيف والمحفظة المقترحة قبل الحفظ.
struct FinanceQuickEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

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
    @State private var hasUserOverriddenAccount = false
    @State private var isSaving = false
    @FocusState private var inputFocused: Bool

    @State private var cachedCategories: [FinanceCategorySnapshot] = []
    @State private var cachedRules: [FinanceRuleSnapshot] = []
    @State private var cachedPastTxs: [FinanceTransactionSnapshot] = []
    @State private var cachedRecentSuggestions: [RecentSuggestion] = []
    @State private var latestParsed: ParsedQuickTransaction?
    @State private var parseTask: Task<Void, Never>?

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var activeAccounts: [FinanceAccount] {
        accounts.filter { !$0.isArchived }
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
        if cachedRecentSuggestions.isEmpty && !transactions.isEmpty {
            cachedRecentSuggestions = buildRecentFinanceSuggestions()
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SmartCaptureField(
                        placeholder: isEnglish ? "e.g., Petrol 5000 or Received 15000 from freelance" : "مثال: بنزين 5000 أو استلمت 15000 من عمل حر",
                        text: $inputText,
                        focus: $inputFocused,
                        systemImage: "banknote.fill",
                        onSubmit: { if canSave { saveTransaction() } },
                        onAnalyze: { _ in }
                    )
                    if !cachedRecentSuggestions.isEmpty {
                        RecentSuggestionRow(
                            title: isEnglish ? "Recent" : "الأخيرة",
                            suggestions: cachedRecentSuggestions
                        )
                    }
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

                        Picker(
                            confirmedType == .transfer
                                ? (isEnglish ? "From Wallet / Account" : "من محفظة / حساب")
                                : (isEnglish ? "Wallet / Account" : "المحفظة / الحساب"),
                            selection: Binding(
                                get: { selectedAccountID },
                                set: { newVal in
                                    hasUserOverriddenAccount = true
                                    selectedAccountID = newVal
                                }
                            )
                        ) {
                            ForEach(activeAccounts) { acc in
                                Label(acc.name, systemImage: acc.kind.systemImage).tag(UUID?.some(acc.id))
                            }
                        }

                        if confirmedType == .transfer {
                            Picker(isEnglish ? "To Wallet / Account" : "إلى محفظة / حساب", selection: $targetAccountID) {
                                ForEach(activeAccounts.filter { $0.id != selectedAccountID }) { acc in
                                    Label(acc.name, systemImage: acc.kind.systemImage).tag(UUID?.some(acc.id))
                                }
                            }

                            if let src = activeAccounts.first(where: { $0.id == selectedAccountID }),
                               let dst = activeAccounts.first(where: { $0.id == targetAccountID }) {
                                HStack(spacing: 8) {
                                    Label(src.name, systemImage: src.kind.systemImage)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppColors.crimson)
                                    Image(systemName: "arrow.left")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(AppColors.electricIndigo)
                                    Label(dst.name, systemImage: dst.kind.systemImage)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppColors.emerald)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    } header: {
                        Text(isEnglish ? "Review & Confirm Details" : "مراجعة التفاصيل وتأكيدها")
                    }

                    if confirmedType != .transfer {
                        Section {
                            let matchingCats = categories.filter { $0.kind == confirmedType }

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(matchingCats.prefix(8)) { cat in
                                        let isSel = selectedCategoryID == cat.id
                                        Button {
                                            withAnimation(.snappy) {
                                                hasUserOverriddenCategory = true
                                                selectedCategoryID = cat.id
                                            }
                                        } label: {
                                            Label(cat.displayName, systemImage: cat.icon)
                                                .font(.caption.weight(isSel ? .bold : .medium))
                                                .foregroundStyle(isSel ? Color.white : theme.colorIdentity.softTintText)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(
                                                    isSel ? theme.colorIdentity.accent : theme.colorIdentity.accent.opacity(0.14),
                                                    in: Capsule()
                                                )
                                                .shadow(color: isSel ? theme.colorIdentity.accent.opacity(0.4) : .clear, radius: 5)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 2)
                            }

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
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .tint(theme.colorIdentity.accent)
            .keyboardSaveBar(
                title: isEnglish ? "Save" : "حفظ",
                tint: AppColors.emerald,
                canSave: canSave,
                isSaving: isSaving,
                action: saveTransaction
            )
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                iPhoneTopBar
            }
            #else
            .navigationTitle(isEnglish ? "Quick Transaction" : "إضافة سريعة")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Save" : "حفظ") { saveTransaction() }
                        .buttonStyle(.borderedProminent)
                        .tint(AppColors.emerald)
                        .disabled(!canSave || isSaving)
                }
            }
            #endif
            .onAppear {
                FinanceStoreService.ensureDefaultsSeeded(in: context)
                refreshSnapshotsIfNeeded()
                if !initialText.isEmpty {
                    inputText = initialText
                }
                if selectedAccountID == nil {
                    selectedAccountID = activeAccounts.first?.id
                }
                if targetAccountID == nil {
                    targetAccountID = activeAccounts.dropFirst().first?.id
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

    #if os(iOS)
    private var iPhoneTopBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Text(isEnglish ? "Cancel" : "إلغاء")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .modifier(AppGlassSurface(shape: Capsule(), interactive: true))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 8)

            Text(isEnglish ? "Quick Add" : "إضافة سريعة")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .modifier(AppGlassSurface(shape: Capsule()))

            Spacer(minLength: 8)

            Button {
                saveTransaction()
            } label: {
                Text(isEnglish ? "Save" : "حفظ")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(
                        canSave && !isSaving ? AppColors.emerald : AppColors.secondaryText.opacity(0.4),
                        in: Capsule()
                    )
                    .shadow(color: canSave ? AppColors.emerald.opacity(0.45) : .clear, radius: 7)
            }
            .buttonStyle(.plain)
            .disabled(!canSave || isSaving)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 8)
    }
    #endif

    private func buildRecentFinanceSuggestions() -> [RecentSuggestion] {
        var seenTitles = Set<String>()
        var items: [RecentSuggestion] = []
        for tx in transactions.prefix(50) where tx.type != .transfer && tx.amount > 0 {
            let key = SmartText.normalize(tx.title)
            guard !key.isEmpty, seenTitles.insert(key).inserted else { continue }
            let amtStr = FinanceAnalyticsEngine.formattedAmount(tx.amount)
            items.append(RecentSuggestion(
                id: tx.id.uuidString,
                title: tx.title,
                subtitle: amtStr,
                systemImage: tx.type == .income ? "arrow.down.left.circle.fill" : "arrow.up.right.circle.fill",
                tint: tx.type == .income ? AppColors.emerald : AppColors.emberCoral,
                action: {
                    withAnimation(.snappy) {
                        confirmedType = tx.type
                        hasUserOverriddenType = true
                        titleText = tx.title
                        amountText = tx.amount.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(tx.amount))" : "\(tx.amount)"
                        selectedCategoryID = tx.categoryID
                        hasUserOverriddenCategory = tx.categoryID != nil
                        if let accID = tx.accountID {
                            selectedAccountID = accID
                            hasUserOverriddenAccount = true
                        }
                        inputText = "\(tx.title) \(amountText)"
                    }
                }
            ))
            if items.count >= 5 { break }
        }
        return items
    }

    @ViewBuilder
    private var suggestionBadge: some View {
        let sug = latestParsed?.categorySuggestion
        HStack(spacing: 8) {
            Image(systemName: (sug?.needsUserReview ?? true) ? "questionmark.circle.fill" : "sparkles")
                .foregroundStyle((sug?.needsUserReview ?? true) ? AppColors.luminousAmber : AppColors.emerald)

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
        return false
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
        if let amt = p.amount, amt > 0 {
            amountText = amt.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(amt))" : "\(amt)"
        } else if p.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            amountText = ""
        }
        if !p.cleanTitle.isEmpty {
            titleText = p.cleanTitle
        }
        if confirmedType == .income && !p.suggestedWorkType.isEmpty {
            workTypeText = p.suggestedWorkType
        }
        if !hasUserOverriddenAccount, let cue = p.suggestedAccountCue {
            if let matched = activeAccounts.first(where: { $0.kind.rawValue == cue }) {
                if confirmedType == .transfer {
                    targetAccountID = matched.id
                } else {
                    selectedAccountID = matched.id
                }
            }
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
