import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// شاشة كل المعاملات: بحث وفلاتر وتجميع يومي وترقيم صفحات، مع حذف وتأكيد وتراجع.
struct FinanceTransactionsListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query(sort: \FinanceAccount.sortOrder) private var accounts: [FinanceAccount]

    @State private var filter: FinanceTransactionsFilter
    @State private var searchText: String
    @State private var loaded: [FinanceTransaction] = []
    @State private var dayAggregates: [String: FinanceTransactionDayAggregate] = [:]
    @State private var summary = FinanceTransactionsResultSummary()
    @State private var scanOffset = 0
    @State private var canLoadMore = true
    @State private var isLoadingFirstPage = false
    @State private var isLoadingMore = false
    @State private var hasAnyTransactions = false
    @State private var showsFilters = false
    @State private var editingTransaction: FinanceTransaction?
    @State private var pendingDeletion: FinanceTransaction?
    @State private var undoNotice: FinanceUndoNotice?
    @State private var loadGeneration = UUID()
    @State private var csvDocument: FinanceCSVDocument?
    @State private var showsCSVExporter = false

    private let pageSize = 50
    private var calendar: Calendar { .gregorian() }
    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(initialFilter: FinanceTransactionsFilter = FinanceTransactionsFilter()) {
        _filter = State(initialValue: initialFilter)
        _searchText = State(initialValue: initialFilter.searchText)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                summaryHeader
                activeFiltersBar
                content
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "All Transactions" : "كل المعاملات")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .searchable(
                text: $searchText,
                prompt: Text(isEnglish ? "Search title, notes, or category" : "ابحث في العنوان أو الملاحظات أو التصنيف")
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        exportFilteredCSV()
                    } label: {
                        Label(isEnglish ? "Export CSV" : "تصدير CSV", systemImage: "square.and.arrow.up")
                    }
                    .disabled(loaded.isEmpty)

                    Button {
                        showsFilters = true
                    } label: {
                        Label(
                            isEnglish ? "Filters" : "الفلاتر",
                            systemImage: filter.activeFilterCount == 0
                                ? "line.3.horizontal.decrease.circle"
                                : "line.3.horizontal.decrease.circle.fill"
                        )
                    }
                }
            }
            .sheet(isPresented: $showsFilters) {
                FinanceTransactionsFilterSheet(
                    filter: $filter,
                    accounts: accounts,
                    categories: categories
                )
                .appSheetPresentation()
            }
            .sheet(item: $editingTransaction, onDismiss: {
                refreshAfterMutation()
            }) { transaction in
                FinanceTransactionEditorView(
                    initialType: transaction.type,
                    editingTransaction: transaction
                ) { snapshot in
                    undoNotice = makeFinanceUndoNotice(
                        message: deleteMessage(snapshot),
                        snapshot: snapshot,
                        in: context,
                        onRestored: {
                            refreshAfterMutation()
                            Task { await FinanceObligationReminder.refresh(in: context) }
                        }
                    )
                }
                .appSheetPresentation()
            }
            .confirmationDialog(
                isEnglish ? "Delete Transaction?" : "حذف المعاملة؟",
                isPresented: Binding(
                    get: { pendingDeletion != nil },
                    set: { if !$0 { pendingDeletion = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { transaction in
                Button(isEnglish ? "Delete" : "حذف", role: .destructive) {
                    delete(transaction)
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {}
            } message: { transaction in
                Text(isEnglish
                    ? "“\(transaction.title)” (\(FinanceAnalyticsEngine.formattedAmount(transaction.amount))) will be deleted. You can undo."
                    : "ستُحذف «\(transaction.title)» (\(FinanceAnalyticsEngine.formattedAmount(transaction.amount))). يمكنك التراجع.")
            }
            .financeUndoBanner($undoNotice)
            .fileExporter(
                isPresented: $showsCSVExporter,
                document: csvDocument,
                contentType: .commaSeparatedText,
                defaultFilename: "transactions-\(DayKey.today(calendar: calendar).rawValue).csv"
            ) { _ in }
        }
        .task {
            reloadFirstPage()
        }
        .task(id: searchText) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            if filter.searchText != searchText {
                filter.searchText = searchText
            }
        }
        .onChange(of: filter) { _, _ in
            reloadFirstPage()
        }
        .onChange(of: filter.searchText) { _, newValue in
            if searchText != newValue { searchText = newValue }
        }
    }

    // MARK: - Query

    private var currentQuery: FinanceTransactionsQuery {
        FinanceTransactionsQuery(filter: filter, categories: categories, calendar: calendar)
    }

    private var sections: [FinanceTransactionDaySection] {
        FinanceTransactionsQuery.groupByDay(loaded, aggregates: dayAggregates, calendar: calendar)
    }

    private var accountNames: [UUID: String] {
        Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0.name) })
    }

    private var categoryByID: [UUID: FinanceCategory] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    private func dayKey(of transaction: FinanceTransaction) -> String {
        FinanceTransactionsQuery.dayKey(for: transaction, calendar: calendar)
    }

    // MARK: - Summary

    private var summaryHeader: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                summaryMetric(
                    isEnglish ? "Confirmed Income" : "دخل مؤكد",
                    value: summary.confirmedIncome,
                    tint: AppColors.emerald
                )
                summaryMetric(
                    isEnglish ? "Confirmed Expenses" : "مصروف مؤكد",
                    value: summary.confirmedExpense,
                    tint: AppColors.crimson
                )
                summaryMetric(
                    isEnglish ? "Net" : "الصافي",
                    value: summary.netConfirmed,
                    tint: summary.netConfirmed < 0 ? AppColors.crimson : AppColors.emerald
                )
            }

            HStack(spacing: 8) {
                if summary.expectedIncome > 0 || summary.expectedExpense > 0 {
                    Text(isEnglish
                        ? "Expected: +\(FinanceAnalyticsEngine.formattedAmount(summary.expectedIncome)) / -\(FinanceAnalyticsEngine.formattedAmount(summary.expectedExpense))"
                        : "متوقع: +\(FinanceAnalyticsEngine.formattedAmount(summary.expectedIncome)) / -\(FinanceAnalyticsEngine.formattedAmount(summary.expectedExpense))")
                        .foregroundStyle(AppColors.luminousAmber)
                }
                if summary.estimatedIncome > 0 || summary.estimatedExpense > 0 {
                    Text(isEnglish
                        ? "Estimated: +\(FinanceAnalyticsEngine.formattedAmount(summary.estimatedIncome)) / -\(FinanceAnalyticsEngine.formattedAmount(summary.estimatedExpense))"
                        : "تقديري: +\(FinanceAnalyticsEngine.formattedAmount(summary.estimatedIncome)) / -\(FinanceAnalyticsEngine.formattedAmount(summary.estimatedExpense))")
                        .foregroundStyle(AppColors.luminousAmber)
                }
                if summary.transferCount > 0 {
                    Text(isEnglish
                        ? "· Transfers: \(summary.transferCount)"
                        : "· تحويلات: \(summary.transferCount)")
                        .foregroundStyle(AppColors.electricIndigo)
                }
                Spacer(minLength: 0)
                Text(isEnglish ? "\(summary.totalCount) result(s)" : "\(summary.totalCount) نتيجة")
                    .foregroundStyle(AppColors.secondaryText)
            }
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private func summaryMetric(_ title: String, value: Double, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(FinanceAnalyticsEngine.formattedAmount(value))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Active filters

    @ViewBuilder
    private var activeFiltersBar: some View {
        if filter.activeFilterCount > 0 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    if filter.dateRange != .thisMonth || filter.dateRange == .custom {
                        filterChip(filter.dateRange.title, systemImage: "calendar") {
                            filter.dateRange = .thisMonth
                        }
                    }

                    if let accountID = filter.accountID,
                       let name = accountNames[accountID] {
                        filterChip(name, systemImage: "creditcard") {
                            filter.accountID = nil
                        }
                    }

                    ForEach(categories.filter { filter.categoryIDs.contains($0.id) }) { category in
                        filterChip(category.displayName, systemImage: category.icon) {
                            filter.categoryIDs.remove(category.id)
                        }
                    }

                    ForEach(FinanceTransactionType.allCases.filter { filter.types.contains($0) }) { type in
                        filterChip(type.title, systemImage: type.systemImage) {
                            filter.types.remove(type)
                        }
                    }

                    ForEach(FinanceConfirmationStatus.allCases.filter { filter.statuses.contains($0) }) { status in
                        filterChip(status.title, systemImage: "checkmark.seal") {
                            filter.statuses.remove(status)
                        }
                    }

                    if !filter.searchText.isEmpty {
                        filterChip("“\(filter.searchText)”", systemImage: "magnifyingglass") {
                            clearSearch()
                        }
                    }

                    Button(isEnglish ? "Clear All" : "مسح الكل") {
                        clearAll()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.crimson)
                    .buttonStyle(.plain)
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, 7)
            }
            .background(.regularMaterial)
        }
    }

    private func filterChip(
        _ title: String,
        systemImage: String,
        onRemove: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption2)
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(AppColors.accent.opacity(0.14), in: Capsule())
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isLoadingFirstPage && loaded.isEmpty {
            ProgressView(isEnglish ? "Loading…" : "جارٍ التحميل…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loaded.isEmpty {
            emptyState
        } else {
            transactionsList
        }
    }

    private var transactionsList: some View {
        List {
            ForEach(sections) { section in
                Section {
                    ForEach(section.transactions) { transaction in
                        row(transaction)
                            .contentShape(Rectangle())
                            .onTapGesture { editingTransaction = transaction }
                            .onAppear { loadMoreIfNeeded(transaction) }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                if transaction.status != .confirmed {
                                    Button {
                                        confirm(transaction)
                                    } label: {
                                        Label(isEnglish ? "Confirm" : "تأكيد", systemImage: "checkmark.circle")
                                    }
                                    .tint(AppColors.emerald)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    pendingDeletion = transaction
                                } label: {
                                    Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button {
                                    editingTransaction = transaction
                                } label: {
                                    Label(isEnglish ? "Edit" : "تعديل", systemImage: "pencil")
                                }
                                if transaction.status != .confirmed {
                                    Button {
                                        confirm(transaction)
                                    } label: {
                                        Label(isEnglish ? "Confirm" : "تأكيد", systemImage: "checkmark.circle")
                                    }
                                }
                                Button(role: .destructive) {
                                    pendingDeletion = transaction
                                } label: {
                                    Label(isEnglish ? "Delete" : "حذف", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    dayHeader(section)
                }
            }

            if canLoadMore {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .listRowSeparator(.hidden)
                .onAppear { loadMore() }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func dayHeader(_ section: FinanceTransactionDaySection) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(dayTitle(section.dayKey))
                .font(.caption.weight(.bold))
                .foregroundStyle(AppColors.secondaryText)
                .textCase(nil)

            Spacer()

            if let aggregate = section.aggregate {
                if aggregate.totalExpected > 0 {
                    Text(isEnglish
                        ? "Expected \(FinanceAnalyticsEngine.formattedAmount(aggregate.totalExpected))"
                        : "متوقع \(FinanceAnalyticsEngine.formattedAmount(aggregate.totalExpected))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                        .textCase(nil)
                }

                if aggregate.transferCount > 0 {
                    Text("⇄ \(aggregate.transferCount)")
                        .font(.caption2)
                        .foregroundStyle(AppColors.electricIndigo)
                        .textCase(nil)
                }

                Text(signedNet(aggregate.netConfirmed))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(aggregate.netConfirmed < 0 ? AppColors.crimson : AppColors.emerald)
                    .textCase(nil)
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if hasAnyTransactions {
            ContentUnavailableView {
                Label(
                    isEnglish ? "No Results" : "لا توجد نتائج",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
            } description: {
                Text(isEnglish
                    ? "No transactions match the selected filters."
                    : "لا توجد معاملات تطابق الفلاتر المحددة.")
            } actions: {
                Button(isEnglish ? "Clear Filters" : "مسح الفلاتر") {
                    clearAll()
                }
                .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView {
                Label(
                    isEnglish ? "No Transactions" : "لا توجد معاملات",
                    systemImage: "list.bullet.rectangle.portrait"
                )
            } description: {
                Text(isEnglish
                    ? "Add income or an expense from the Finance screen."
                    : "أضف دخلاً أو مصروفاً من شاشة المالية.")
            }
        }
    }

    // MARK: - Row

    private func row(_ transaction: FinanceTransaction) -> some View {
        let category = transaction.categoryID.flatMap { categoryByID[$0] }
        let direction = transferDirection(transaction)

        return HStack(spacing: 10) {
            Image(systemName: category?.icon ?? transaction.type.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint(transaction))
                .frame(width: 32, height: 32)
                .background(tint(transaction).opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(transaction.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    if transaction.status != .confirmed {
                        Text(transaction.status.title)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                    }
                }

                HStack(spacing: 5) {
                    Text(subtitle(transaction, category: category))
                    if let direction {
                        Text("· \(direction.text)")
                            .foregroundStyle(direction.tint)
                    }
                }
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(signedAmount(transaction))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint(transaction))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 4)
    }

    private func subtitle(_ transaction: FinanceTransaction, category: FinanceCategory?) -> String {
        var parts: [String] = []
        if let category {
            parts.append(category.displayName)
        } else if transaction.type == .transfer {
            parts.append(transferRoute(transaction))
        }

        if transaction.type != .transfer,
           let accountID = transaction.accountID,
           let name = accountNames[accountID] {
            parts.append(name)
        }

        parts.append(transaction.date.formatted(
            .dateTime.hour().minute().locale(AppLocale.current)
        ))
        return parts.joined(separator: " · ")
    }

    private func transferRoute(_ transaction: FinanceTransaction) -> String {
        let source = transaction.accountID.flatMap { accountNames[$0] } ?? "—"
        let target = transaction.targetAccountID.flatMap { accountNames[$0] } ?? "—"
        return "\(source) → \(target)"
    }

    /// اتجاه التحويل فقط عند فلترة حساب واحد، حتى لا تُعرض التحويلات الداخلة/الخارجة بلا توضيح.
    private func transferDirection(_ transaction: FinanceTransaction) -> (text: String, tint: Color)? {
        guard transaction.type == .transfer, let filterAccountID = filter.accountID else { return nil }
        if transaction.targetAccountID == filterAccountID {
            return (isEnglish ? "Incoming" : "داخل", AppColors.emerald)
        }
        if transaction.accountID == filterAccountID {
            return (isEnglish ? "Outgoing" : "خارج", AppColors.electricIndigo)
        }
        return nil
    }

    private func tint(_ transaction: FinanceTransaction) -> Color {
        if transaction.status != .confirmed { return AppColors.luminousAmber }
        switch transaction.type {
        case .income:   return AppColors.emerald
        case .expense:  return AppColors.crimson
        case .transfer: return AppColors.electricIndigo
        }
    }

    private func signedAmount(_ transaction: FinanceTransaction) -> String {
        let base = FinanceAnalyticsEngine.formattedAmount(transaction.amount)
        switch transaction.type {
        case .income:   return "+\(base)"
        case .expense:  return "-\(base)"
        case .transfer: return base
        }
    }

    private func signedNet(_ value: Double) -> String {
        let base = FinanceAnalyticsEngine.formattedAmount(abs(value))
        if value > 0 { return "+\(base)" }
        if value < 0 { return "-\(base)" }
        return base
    }

    private func dayTitle(_ rawValue: String) -> String {
        guard let day = DayKey(rawValue: rawValue) else { return rawValue }
        let today = DayKey(date: .now, timeZone: calendar.timeZone)
        if day == today { return isEnglish ? "Today" : "اليوم" }
        if day == today.adding(days: -1) { return isEnglish ? "Yesterday" : "أمس" }
        return day.date(in: calendar.timeZone).formatted(
            .dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.current)
        )
    }

    // MARK: - Loading

    private func reloadFirstPage() {
        let generation = UUID()
        loadGeneration = generation
        isLoadingFirstPage = true
        let query = currentQuery

        do {
            let page = try query.fetchPage(in: context, from: 0, limit: pageSize)
            guard loadGeneration == generation else { return }

            loaded = page.items
            scanOffset = page.nextOffset
            canLoadMore = !page.isExhausted
            summary = try query.summary(in: context)
            dayAggregates = try query.dayAggregates(
                for: page.items.map { dayKey(of: $0) },
                in: context
            )
            hasAnyTransactions = try context.fetchCount(
                FetchDescriptor<FinanceTransaction>()
            ) > 0
            isLoadingFirstPage = false
        } catch {
            guard loadGeneration == generation else { return }
            loaded = []
            scanOffset = 0
            canLoadMore = false
            summary = FinanceTransactionsResultSummary()
            dayAggregates = [:]
            isLoadingFirstPage = false
        }
    }

    private func loadMoreIfNeeded(_ transaction: FinanceTransaction) {
        guard loaded.last?.id == transaction.id else { return }
        loadMore()
    }

    private func loadMore() {
        guard canLoadMore, !isLoadingMore, !isLoadingFirstPage else { return }
        isLoadingMore = true
        let query = currentQuery
        let offset = scanOffset

        do {
            let page = try query.fetchPage(in: context, from: offset, limit: pageSize)
            let existing = Set(loaded.map(\.id))
            let newItems = page.items.filter { !existing.contains($0.id) }
            loaded.append(contentsOf: newItems)
            scanOffset = page.nextOffset
            canLoadMore = !page.isExhausted
            dayAggregates = try query.dayAggregates(
                for: loaded.map { dayKey(of: $0) },
                in: context
            )
            isLoadingMore = false
        } catch {
            isLoadingMore = false
        }
    }

    /// يستبدل النافذة المحمّلة بنفس عدد الصفحات تقريباً بعد حذف/تأكيد/تعديل،
    /// ويحدّث الملخص وإجماليات الأيام دون إعادة تحميل الجدول كله.
    private func refreshAfterMutation() {
        let query = currentQuery
        let target = max(pageSize, loaded.count)
        var refreshed: [FinanceTransaction] = []
        var offset = 0
        var exhausted = false

        do {
            while refreshed.count < target {
                let page = try query.fetchPage(in: context, from: offset, limit: pageSize)
                refreshed.append(contentsOf: page.items)
                offset = page.nextOffset
                exhausted = page.isExhausted
                if page.items.isEmpty { break }
            }

            loaded = refreshed
            scanOffset = offset
            canLoadMore = !exhausted
            summary = try query.summary(in: context)
            dayAggregates = try query.dayAggregates(
                for: refreshed.map { dayKey(of: $0) },
                in: context
            )
            hasAnyTransactions = try context.fetchCount(
                FetchDescriptor<FinanceTransaction>()
            ) > 0
        } catch {
            // نُبقي الحالة السابقة إن فشل التحديث.
        }
    }

    // MARK: - Actions

    private func delete(_ transaction: FinanceTransaction) {
        let snapshot = FinanceDeletionService.deleteTransaction(transaction, in: context)
        pendingDeletion = nil
        refreshAfterMutation()
        undoNotice = makeFinanceUndoNotice(
            message: deleteMessage(snapshot),
            snapshot: snapshot,
            in: context,
            onRestored: {
                refreshAfterMutation()
                Task { await FinanceObligationReminder.refresh(in: context) }
            }
        )
        Task { await FinanceObligationReminder.refresh(in: context) }
    }

    private func confirm(_ transaction: FinanceTransaction) {
        let title = transaction.title
        let snapshot = FinanceDeletionService.confirmTransaction(transaction, in: context)
        refreshAfterMutation()
        undoNotice = FinanceUndoNotice(
            message: isEnglish ? "“\(title)” confirmed" : "تم تأكيد «\(title)»"
        ) {
            try? FinanceDeletionService.restoreTransactionStatus(snapshot, in: context)
            refreshAfterMutation()
        }
    }

    private func deleteMessage(_ snapshot: DeletedFinanceSnapshot) -> String {
        isEnglish ? "Deleted “\(snapshot.label)”" : "حُذفت «\(snapshot.label)»"
    }

    private func clearSearch() {
        searchText = ""
        filter.searchText = ""
    }

    private func clearAll() {
        searchText = ""
        filter = FinanceTransactionsFilter()
    }

    private func exportFilteredCSV() {
        let query = currentQuery
        var allMatching: [FinanceTransaction] = []
        var offset = 0
        do {
            while true {
                let page = try query.fetchPage(in: context, from: offset, limit: 200)
                allMatching.append(contentsOf: page.items)
                offset = page.nextOffset
                if page.isExhausted || page.items.isEmpty { break }
            }
        } catch {
            allMatching = loaded
        }
        let csv = FinanceAnalyticsEngine.exportCSV(
            transactions: allMatching,
            categories: categories,
            accounts: accounts,
            isEnglish: isEnglish
        )
        csvDocument = FinanceCSVDocument(csv: csv)
        showsCSVExporter = true
    }
}

private struct FinanceCSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    var csv: String

    init(csv: String = "") {
        self.csv = csv
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let string = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        csv = string
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(csv.utf8))
    }
}
