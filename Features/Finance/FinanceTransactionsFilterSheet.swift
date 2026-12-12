import SwiftUI

/// ورقة فلاتر شاشة كل المعاملات. تعدّل الفلتر مباشرة، ولا يُحفظ بين الجلسات.
struct FinanceTransactionsFilterSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var filter: FinanceTransactionsFilter
    let accounts: [FinanceAccount]
    let categories: [FinanceCategory]

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        NavigationStack {
            Form {
                dateSection
                accountSection
                typeSection
                statusSection
                categorySection
            }
            .formStyle(.grouped)
            .navigationTitle(isEnglish ? "Filters" : "الفلاتر")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Reset" : "إعادة تعيين") {
                        reset()
                    }
                    .disabled(filter.activeFilterCount == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Date

    private var dateSection: some View {
        Section {
            Picker(isEnglish ? "Period" : "الفترة", selection: $filter.dateRange) {
                ForEach(FinanceTransactionsDateRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            }

            if filter.dateRange == .custom {
                DatePicker(
                    isEnglish ? "From" : "من",
                    selection: $filter.customStart,
                    displayedComponents: .date
                )
                DatePicker(
                    isEnglish ? "To" : "إلى",
                    selection: $filter.customEnd,
                    displayedComponents: .date
                )
            }
        } header: {
            Text(isEnglish ? "Date Range" : "نطاق التاريخ")
        } footer: {
            Text(isEnglish
                ? "Default is the current month. Filters are not saved between sessions."
                : "الفترة الافتراضية هي الشهر الحالي. الفلاتر لا تُحفظ بين الجلسات.")
        }
    }

    // MARK: - Account

    private var accountSection: some View {
        Section {
            Picker(isEnglish ? "Account" : "الحساب", selection: $filter.accountID) {
                Text(isEnglish ? "All Accounts" : "كل الحسابات").tag(UUID?.none)
                ForEach(accounts) { account in
                    Text(account.name).tag(UUID?.some(account.id))
                }
            }
        } header: {
            Text(isEnglish ? "Account" : "الحساب")
        } footer: {
            Text(isEnglish
                ? "When one account is selected, incoming and outgoing transfers are both shown and labeled."
                : "عند اختيار حساب واحد تُعرض التحويلات الداخلة والخارجة معاً مع توضيح الاتجاه.")
        }
    }

    // MARK: - Type

    private var typeSection: some View {
        Section {
            ForEach(FinanceTransactionType.allCases) { type in
                Toggle(isOn: binding(for: type)) {
                    Label(type.title, systemImage: type.systemImage)
                }
            }
        } header: {
            Text(isEnglish ? "Type" : "النوع")
        }
    }

    private func binding(for type: FinanceTransactionType) -> Binding<Bool> {
        Binding(
            get: { filter.types.contains(type) },
            set: { isOn in
                if isOn { filter.types.insert(type) } else { filter.types.remove(type) }
            }
        )
    }

    // MARK: - Status

    private var statusSection: some View {
        Section {
            ForEach(FinanceConfirmationStatus.allCases) { status in
                Toggle(isOn: binding(for: status)) {
                    Text(status.title)
                }
            }
        } header: {
            Text(isEnglish ? "Status" : "الحالة")
        } footer: {
            Text(isEnglish
                ? "Actual totals always count confirmed transactions only. Expected and estimated amounts are shown separately."
                : "الإجماليات الفعلية تحتسب المعاملات المؤكدة فقط. المتوقع والتقديري يُعرضان منفصلين.")
        }
    }

    private func binding(for status: FinanceConfirmationStatus) -> Binding<Bool> {
        Binding(
            get: { filter.statuses.contains(status) },
            set: { isOn in
                if isOn { filter.statuses.insert(status) } else { filter.statuses.remove(status) }
            }
        )
    }

    // MARK: - Categories

    private var categorySection: some View {
        Section {
            if categories.isEmpty {
                Text(isEnglish ? "No categories yet." : "لا توجد تصنيفات بعد.")
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(categories) { category in
                    Button {
                        toggle(category)
                    } label: {
                        HStack {
                            Label(category.displayName, systemImage: category.icon)
                                .foregroundStyle(Color.primary)
                            Spacer()
                            if filter.categoryIDs.contains(category.id) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(AppColors.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            HStack {
                Text(isEnglish ? "Categories" : "التصنيفات")
                Spacer()
                if !filter.categoryIDs.isEmpty {
                    Button(isEnglish ? "Clear" : "مسح") {
                        filter.categoryIDs.removeAll()
                    }
                    .font(.caption.weight(.semibold))
                }
            }
        } footer: {
            Text(isEnglish
                ? "Select one or more categories. Clear to include all."
                : "اختر تصنيفاً أو أكثر. امسح الاختيار لتشمل الكل.")
        }
    }

    private func toggle(_ category: FinanceCategory) {
        if filter.categoryIDs.contains(category.id) {
            filter.categoryIDs.remove(category.id)
        } else {
            filter.categoryIDs.insert(category.id)
        }
    }

    private func reset() {
        filter = FinanceTransactionsFilter()
    }
}
