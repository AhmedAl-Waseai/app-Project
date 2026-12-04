import SwiftUI
import SwiftData

/// شاشة إعداد ملف الدخل المرن (متغير/يومي/ثابت/مختلط) والتصنيفات المخصصة والميزانيات.
struct FinanceSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var budgets: [FinanceBudget]

    @AppStorage(AppSettingsKeys.financeIncomePattern) private var patternRaw = IncomePattern.variableDaily.rawValue
    @AppStorage(AppSettingsKeys.financeCurrencyCode) private var currencyCode = ""
    @AppStorage(AppSettingsKeys.financeHasCompletedSetup) private var hasCompletedSetup = false

    @State private var newCategoryName = ""
    @State private var newCategoryKind: FinanceTransactionType = .expense
    @State private var newCategoryKeywords = ""
    @State private var budgetCategoryID: UUID?
    @State private var budgetLimitText = ""

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var selectedPattern: IncomePattern {
        IncomePattern(rawValue: patternRaw) ?? .variableDaily
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(IncomePattern.allCases) { pattern in
                        Button {
                            patternRaw = pattern.rawValue
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: pattern.systemImage)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(selectedPattern == pattern ? .white : AppColors.financeSage)
                                    .frame(width: 34, height: 34)
                                    .background(
                                        selectedPattern == pattern ? AppColors.financeSage : AppColors.financeSage.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pattern.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(pattern.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(AppColors.secondaryText)
                                }

                                Spacer()

                                if selectedPattern == pattern {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(AppColors.financeSage)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(isEnglish ? "Income Pattern" : "نمط الدخل")
                } footer: {
                    Text(isEnglish
                        ? "You can change this anytime. No fixed salary is assumed or required."
                        : "يمكنك تغيير نمط الدخل في أي وقت. لا يُفرض عليك إدخال راتب ثابت أو متوقع.")
                }

                Section {
                    TextField(
                        isEnglish ? "Currency symbol or code (optional, e.g. SAR, YER, USD)" : "العملة (اختياري، مثل: ر.ي، ر.س، USD)",
                        text: $currencyCode
                    )
                } header: {
                    Text(isEnglish ? "Currency Display" : "العملة")
                }

                Section {
                    Picker(isEnglish ? "Type" : "النوع", selection: $newCategoryKind) {
                        Text(isEnglish ? "Expense" : "مصروف").tag(FinanceTransactionType.expense)
                        Text(isEnglish ? "Income" : "دخل").tag(FinanceTransactionType.income)
                    }
                    .pickerStyle(.segmented)

                    TextField(isEnglish ? "Custom category name" : "اسم التصنيف الجديد", text: $newCategoryName)
                    TextField(isEnglish ? "Keywords (comma separated)" : "كلمات مفتاحية للتصنيف الذكي (اختياري)", text: $newCategoryKeywords)

                    Button(isEnglish ? "Add Category" : "إضافة تصنيف مخصص") {
                        addCustomCategory()
                    }
                    .disabled(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text(isEnglish ? "Custom Categories" : "تصنيفات مخصصة")
                }

                Section {
                    let expenseCats = categories.filter { $0.kind == .expense && !$0.isUncategorized }
                    Picker(isEnglish ? "Category" : "التصنيف", selection: $budgetCategoryID) {
                        Text(isEnglish ? "Choose category" : "اختر تصنيفاً").tag(UUID?.none)
                        ForEach(expenseCats) { cat in
                            Text(cat.displayName).tag(UUID?.some(cat.id))
                        }
                    }

                    TextField(isEnglish ? "Monthly limit" : "الحد الشهري الاختياري", text: $budgetLimitText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif

                    Button(isEnglish ? "Save Category Budget" : "حفظ ميزانية التصنيف") {
                        saveBudget()
                    }
                    .disabled(budgetCategoryID == nil || Double(FinanceQuickEntryParser.convertArabicIndicDigits(budgetLimitText)) == nil)
                } header: {
                    Text(isEnglish ? "Optional Category Budgets" : "ميزانيات التصنيفات (اختياري)")
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isEnglish ? "Finance Setup" : "إعداد الملف المالي")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "تم") {
                        hasCompletedSetup = true
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.financeSage)
                }
            }
        }
    }

    private func addCustomCategory() {
        let name = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let keywords = newCategoryKeywords
            .split(whereSeparator: { $0 == "," || $0 == "،" })
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let cat = FinanceCategory(
            key: "custom_\(UUID().uuidString.prefix(8))",
            nameAr: name,
            nameEn: name,
            kind: newCategoryKind,
            icon: newCategoryKind == .income ? "sparkles" : "tag.fill",
            colorName: newCategoryKind == .income ? "teal" : "indigo",
            keywords: keywords,
            isSystem: false,
            sortOrder: 50
        )
        context.insert(cat)
        try? context.save()
        newCategoryName = ""
        newCategoryKeywords = ""
    }

    private func saveBudget() {
        let converted = FinanceQuickEntryParser.convertArabicIndicDigits(budgetLimitText)
        guard let catID = budgetCategoryID, let limit = Double(converted), limit > 0 else { return }
        if let existing = budgets.first(where: { $0.categoryID == catID }) {
            existing.monthlyLimit = limit
            existing.isEnabled = true
            existing.updatedAt = .now
        } else {
            context.insert(FinanceBudget(categoryID: catID, monthlyLimit: limit))
        }
        try? context.save()
        budgetLimitText = ""
    }
}
