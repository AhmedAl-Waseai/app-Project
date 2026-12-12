import SwiftUI
import SwiftData
import UniformTypeIdentifiers

private enum LibraryWorkspaceTab: String, CaseIterable, Identifiable {
    case books = "الكتب"
    case courses = "الدورات والمهارات"
    case knowledge = "المعرفة والاقتباسات"

    var id: String { rawValue }
}

private enum LibraryStatusFilter: String, CaseIterable, Identifiable {
    case all = "الكل"
    case reading = "قيد القراءة"
    case planned = "مخطط لها"
    case completed = "مكتملة"

    var id: String { rawValue }
}

/// شاشة "مكتبتي" الموحدة: الكتب (PDF والورقية) + الدورات والمهارات + المعرفة والاقتباسات (المرحلة 6).
struct MyLibraryView: View {
    var showsCloseButton: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]

    @State private var activeTab: LibraryWorkspaceTab = .books
    @State private var books: [LibraryBook] = LibraryPersistence.loadBooks()
    @State private var courses: [LearningCourse] = LearningKnowledgeStore.loadCourses()
    @State private var knowledgeEntries: [KnowledgeEntry] = LearningKnowledgeStore.loadKnowledge()

    @State private var filter: LibraryStatusFilter = .all
    @State private var knowledgeKindFilter: KnowledgeItemKind? = nil
    @State private var searchText = ""

    @State private var showsAddSheet = false
    @State private var editingBook: LibraryBook?
    @State private var sessionBook: LibraryBook?
    @State private var readerHabit: Habit?

    @State private var showsAddCourseSheet = false
    @State private var editingCourse: LearningCourse?
    @State private var detailCourse: LearningCourse?

    @State private var showsAddKnowledgeSheet = false
    @State private var prefilledKnowledgeBookID: UUID?
    @AppStorage(AppSettingsKeys.macLibraryInspectorVisible) private var showsInspector = true
    @State private var selectedBookID: UUID?
    @State private var selectedCourseID: UUID?
    @State private var selectedKnowledgeID: UUID?

    private var filteredBooks: [LibraryBook] {
        let byStatus: [LibraryBook] = switch filter {
        case .all: books
        case .reading: books.filter { $0.status == .reading }
        case .planned: books.filter { $0.status == .planned }
        case .completed: books.filter { $0.status == .completed }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return byStatus }
        return byStatus.filter {
            $0.title.localizedStandardContains(query) || $0.author.localizedStandardContains(query)
        }
    }

    private var filteredCourses: [LearningCourse] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return courses }
        return courses.filter {
            $0.title.localizedStandardContains(query)
                || $0.skillName.localizedStandardContains(query)
                || $0.provider.localizedStandardContains(query)
        }
    }

    private var filteredKnowledge: [KnowledgeEntry] {
        LearningKnowledgeStore.searchKnowledge(
            query: searchText,
            kind: knowledgeKindFilter
        )
    }

    var body: some View {
        if showsCloseButton {
            NavigationStack {
                mainContent
            }
        } else {
            mainContent
        }
    }

    private var selectedBook: LibraryBook? {
        filteredBooks.first { $0.id == selectedBookID }
            ?? books.first { $0.id == selectedBookID }
            ?? filteredBooks.first
    }

    private var selectedCourse: LearningCourse? {
        filteredCourses.first { $0.id == selectedCourseID }
            ?? courses.first { $0.id == selectedCourseID }
            ?? filteredCourses.first
    }

    private var selectedKnowledge: KnowledgeEntry? {
        filteredKnowledge.first { $0.id == selectedKnowledgeID }
            ?? knowledgeEntries.first { $0.id == selectedKnowledgeID }
            ?? filteredKnowledge.first
    }

    private var hasInspectorSelection: Bool {
        switch activeTab {
        case .books: selectedBook != nil
        case .courses: selectedCourse != nil
        case .knowledge: selectedKnowledge != nil
        }
    }

    private var mainContent: some View {
            Group {
                #if os(macOS)
                GeometryReader { geo in
                    macOSWorkspace(sizeClass: MacWorkspaceSizeClass(width: geo.size.width))
                }
                #else
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        Picker("القسم", selection: $activeTab) {
                            ForEach(LibraryWorkspaceTab.allCases) { tab in
                                Text(tab.rawValue).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)

                        switch activeTab {
                        case .books:
                            booksTabContent
                        case .courses:
                            coursesTabContent
                        case .knowledge:
                            knowledgeTabContent
                        }
                    }
                    .appScreenContent(maxWidth: 780)
                }
                #endif
            }
            .appScreenBackground()
            .appNativeNavigation("مكتبتي والمعرفة", displayMode: .inline)
            .searchable(text: $searchText, prompt: searchPrompt)
            .toolbar {
                if showsCloseButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("إغلاق") { dismiss() }
                    }
                }
                #if os(macOS)
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(.snappy) { showsInspector.toggle() }
                    } label: {
                        Label("التفاصيل", systemImage: "sidebar.right")
                    }
                }
                #endif
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        switch activeTab {
                        case .books: showsAddSheet = true
                        case .courses: showsAddCourseSheet = true
                        case .knowledge:
                            prefilledKnowledgeBookID = nil
                            showsAddKnowledgeSheet = true
                        }
                    } label: {
                        Label("إضافة", systemImage: "plus")
                    }
                }
            }
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
                withAnimation(.snappy) { showsInspector.toggle() }
            }
            #endif
            .sheet(isPresented: $showsAddSheet, onDismiss: reloadAll) {
                AddEditLibraryBookSheet(habits: habits, goals: goals) { reloadAll() }
                    .appSheetPresentation()
            }
            .sheet(item: $editingBook, onDismiss: reloadAll) { book in
                AddEditLibraryBookSheet(book: book, habits: habits, goals: goals) { reloadAll() }
                    .appSheetPresentation()
            }
            .sheet(item: $sessionBook, onDismiss: reloadAll) { book in
                QuickLibrarySessionSheet(
                    book: book,
                    linkedHabit: book.linkedHabitID.flatMap { id in habits.first(where: { $0.id == id }) }
                ) { reloadAll() }
                    .appSheetPresentation()
            }
            .sheet(item: $readerHabit, onDismiss: reloadAll) { habit in
                PDFBookReaderView(habit: habit)
                    .appSheetPresentation()
            }
            .sheet(isPresented: $showsAddCourseSheet, onDismiss: reloadAll) {
                AddEditCourseSheet(habits: habits, goals: goals) { reloadAll() }
                    .appSheetPresentation()
            }
            .sheet(item: $editingCourse, onDismiss: reloadAll) { course in
                AddEditCourseSheet(course: course, habits: habits, goals: goals) { reloadAll() }
                    .appSheetPresentation()
            }
            .sheet(item: $detailCourse, onDismiss: reloadAll) { course in
                CourseDetailSheet(course: course) { reloadAll() }
                    .appSheetPresentation()
            }
            .sheet(isPresented: $showsAddKnowledgeSheet, onDismiss: reloadAll) {
                AddKnowledgeEntrySheet(
                    books: books,
                    courses: courses,
                    goals: goals,
                    initialBookID: prefilledKnowledgeBookID
                ) { reloadAll() }
                    .appSheetPresentation()
            }
            .onAppear(perform: reloadAll)
    }

    private var searchPrompt: String {
        switch activeTab {
        case .books: "ابحث عن كتاب أو مؤلف"
        case .courses: "ابحث عن دورة أو مهارة"
        case .knowledge: "ابحث في الملاحظات والاقتباسات"
        }
    }

    // MARK: - Books Tab

    @ViewBuilder
    private var booksTabContent: some View {
        statusFilterBar

        if filteredBooks.isEmpty {
            EmptyStateView(
                title: books.isEmpty ? "مكتبتك فارغة" : "لا توجد كتب مطابقة",
                systemImage: "books.vertical.fill",
                description: books.isEmpty
                    ? "أضف كتابك الأول (ورقي أو PDF) واربطه بعادة قراءة أو هدف."
                    : "جرّب تغيير الفلتر أو البحث بعنوان آخر.",
                actionTitle: "إضافة كتاب",
                action: { showsAddSheet = true }
            )
        } else {
            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(filteredBooks) { book in
                    bookCard(book)
                }
            }
        }
    }

    private var statusFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryStatusFilter.allCases) { item in
                    let isSelected = filter == item
                    Button {
                        withAnimation(.snappy) { filter = item }
                    } label: {
                        Text(item.rawValue)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isSelected ? .white : AppColors.secondaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? theme.colorIdentity.accent : AppColors.cardBackground,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule().strokeBorder(AppColors.cardStroke, lineWidth: isSelected ? 0 : 0.9)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func bookCard(_ book: LibraryBook) -> some View {
        let sessionsCount = LibraryPersistence.sessions(for: book.id).count
        let knowledgeCount = knowledgeEntries.filter { $0.linkedBookID == book.id }.count
        let linkedHabit = book.linkedHabitID.flatMap { id in habits.first(where: { $0.id == id }) }

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                IconTile(
                    systemImage: book.status.systemImage,
                    tint: book.status == .completed ? AppColors.emerald : theme.colorIdentity.accent,
                    size: 40
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title)
                        .font(AppTypography.rowTitle)
                    if !book.author.isEmpty {
                        Text(book.author)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                Spacer()

                Text(book.status.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(book.status == .completed ? AppColors.emerald : theme.colorIdentity.softTintText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(theme.colorIdentity.accent.opacity(0.12), in: Capsule())
            }

            if let total = book.totalPages, total > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("ص \(book.currentPage) من \(total)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                        Spacer()
                        Text("\(Int((book.completionFraction * 100).rounded()))٪")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(theme.colorIdentity.accent)
                    }
                    ProgressBar(
                        fraction: book.completionFraction,
                        tint: book.status == .completed ? AppColors.emerald : theme.colorIdentity.accent,
                        height: 6
                    )
                }
            }

            HStack(spacing: 8) {
                Button {
                    sessionBook = book
                } label: {
                    Label("تسجيل قراءة", systemImage: "book.pages.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.colorIdentity.accent)
                .controlSize(.small)

                Button {
                    prefilledKnowledgeBookID = book.id
                    showsAddKnowledgeSheet = true
                } label: {
                    Label("اقتباس/فائدة", systemImage: "quote.opening")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if let linkedHabit,
                   HabitSmartPersistence.profile(for: linkedHabit.id).bookConfig.hasPDF {
                    Button {
                        readerHabit = linkedHabit
                    } label: {
                        Label("PDF", systemImage: "doc.text.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Spacer()

                if sessionsCount > 0 || knowledgeCount > 0 {
                    Text("\(sessionsCount) جلسات · \(knowledgeCount) فوائد")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 20, glowTint: selectedBook?.id == book.id ? theme.colorIdentity.accent : nil)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        #if os(macOS)
        .onTapGesture { selectedBookID = book.id }
        #endif
        .contextMenu {
            Button("تعديل الكتاب", systemImage: "pencil") { editingBook = book }
            Button("حذف السجل", systemImage: "trash", role: .destructive) {
                LibraryPersistence.deleteBookRecord(id: book.id)
                reloadAll()
            }
        }
    }

    // MARK: - Courses & Skills Tab

    @ViewBuilder
    private var coursesTabContent: some View {
        if filteredCourses.isEmpty {
            EmptyStateView(
                title: "لا توجد دورات أو مهارات",
                systemImage: "graduationcap.fill",
                description: "أضف دورة أو مسار مهارة مع دروسه واربطه بأهدافك.",
                actionTitle: "إضافة دورة",
                action: { showsAddCourseSheet = true }
            )
        } else {
            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(filteredCourses) { course in
                    courseCard(course)
                }
            }
        }
    }

    private func courseCard(_ course: LearningCourse) -> some View {
        let linkedGoal = course.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id }) }

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                IconTile(
                    systemImage: course.status.systemImage,
                    tint: course.status == .completed ? AppColors.emerald : AppColors.electricIndigo,
                    size: 40
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(course.title)
                        .font(AppTypography.rowTitle)
                    HStack(spacing: 6) {
                        if !course.skillName.isEmpty {
                            Text(course.skillName)
                        }
                        if !course.provider.isEmpty {
                            Text("· \(course.provider)")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                }
                Spacer()
                Text(course.status.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(course.status == .completed ? AppColors.emerald : AppColors.electricIndigo)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppColors.electricIndigo.opacity(0.12), in: Capsule())
            }

            if !course.lessons.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(course.completedLessonsCount) من \(course.lessons.count) دروس")
                            .font(.caption.monospacedDigit().weight(.semibold))
                        Spacer()
                        Text("\(Int((course.completionFraction * 100).rounded()))٪")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(theme.colorIdentity.accent)
                    }
                    ProgressBar(
                        fraction: course.completionFraction,
                        tint: course.status == .completed ? AppColors.emerald : theme.colorIdentity.accent,
                        height: 6
                    )
                }
            }

            HStack(spacing: 8) {
                Button {
                    detailCourse = course
                } label: {
                    Label("إدارة الدروس", systemImage: "list.bullet.rectangle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.colorIdentity.accent)
                .controlSize(.small)

                if let linkedGoal {
                    Text("الهدف: \(linkedGoal.title)")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 20, glowTint: selectedCourse?.id == course.id ? theme.colorIdentity.accent : nil)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        #if os(macOS)
        .onTapGesture { selectedCourseID = course.id }
        #endif
        .contextMenu {
            Button("تعديل الدورة", systemImage: "pencil") { editingCourse = course }
            Button("حذف الدورة", systemImage: "trash", role: .destructive) {
                LearningKnowledgeStore.deleteCourse(id: course.id)
                reloadAll()
            }
        }
    }

    // MARK: - Knowledge Tab

    @ViewBuilder
    private var knowledgeTabContent: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                knowledgeFilterChip(title: "الكل", kind: nil)
                ForEach(KnowledgeItemKind.allCases) { kind in
                    knowledgeFilterChip(title: kind.title, kind: kind)
                }
            }
        }

        if filteredKnowledge.isEmpty {
            EmptyStateView(
                title: "سجل المعرفة فارغ",
                systemImage: "quote.bubble.fill",
                description: "احفظ ملاحظاتك وتظليلاتك واقتباساتك واربطها بالكتب أو الدورات أو الأهداف.",
                actionTitle: "إضافة بطاقة معرفة",
                action: {
                    prefilledKnowledgeBookID = nil
                    showsAddKnowledgeSheet = true
                }
            )
        } else {
            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(filteredKnowledge) { entry in
                    knowledgeCard(entry)
                }
            }
        }
    }

    private func knowledgeFilterChip(title: String, kind: KnowledgeItemKind?) -> some View {
        let isSelected = knowledgeKindFilter == kind
        return Button {
            withAnimation(.snappy) { knowledgeKindFilter = kind }
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(isSelected ? .white : AppColors.secondaryText)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    isSelected ? theme.colorIdentity.accent : AppColors.cardBackground,
                    in: Capsule()
                )
                .overlay {
                    Capsule().strokeBorder(AppColors.cardStroke, lineWidth: isSelected ? 0 : 0.9)
                }
        }
        .buttonStyle(.plain)
    }

    private func knowledgeCard(_ entry: KnowledgeEntry) -> some View {
        let bookTitle = entry.linkedBookID.flatMap { id in books.first(where: { $0.id == id })?.title }
        let goalTitle = entry.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id })?.title }

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(entry.kind.title, systemImage: entry.kind.systemImage)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(theme.colorIdentity.accent)
                Spacer()
                if let page = entry.sourcePage {
                    Text("ص \(page)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
            }

            if !entry.title.isEmpty {
                Text(entry.title)
                    .font(AppTypography.rowTitle)
            }
            Text(entry.content)
                .font(.subheadline)
                .foregroundStyle(Color.primary)

            if bookTitle != nil || goalTitle != nil || !entry.tags.isEmpty {
                HStack(spacing: 6) {
                    if let bookTitle {
                        Text("📖 \(bookTitle)")
                    }
                    if let goalTitle {
                        Text("🎯 \(goalTitle)")
                    }
                    if !entry.tags.isEmpty {
                        Text(entry.tags.map { "#\($0)" }.joined(separator: " "))
                    }
                }
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(1)
            }
        }
        .appCard(padding: 14, cornerRadius: 18, glowTint: selectedKnowledge?.id == entry.id ? theme.colorIdentity.accent : nil)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        #if os(macOS)
        .onTapGesture { selectedKnowledgeID = entry.id }
        #endif
        .contextMenu {
            Button("حذف", systemImage: "trash", role: .destructive) {
                LearningKnowledgeStore.deleteKnowledge(id: entry.id)
                reloadAll()
            }
        }
    }

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let showSideInspector = showsInspector && sizeClass != .compact && hasInspectorSelection
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 345 : 300

        return HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    Picker("القسم", selection: $activeTab) {
                        ForEach(LibraryWorkspaceTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch activeTab {
                    case .books:
                        booksTabContent
                    case .courses:
                        coursesTabContent
                    case .knowledge:
                        knowledgeTabContent
                    }
                }
                .appScreenContent(maxWidth: 860)
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

            if showSideInspector {
                Divider()
                macOSInspector
                    .frame(width: inspectorWidth)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private var macOSInspector: some View {
        switch activeTab {
        case .books:
            if let book = selectedBook {
                bookInspector(book)
            }
        case .courses:
            if let course = selectedCourse {
                courseInspector(course)
            }
        case .knowledge:
            if let entry = selectedKnowledge {
                knowledgeInspector(entry)
            }
        }
    }

    private func bookInspector(_ book: LibraryBook) -> some View {
        let sessionsCount = LibraryPersistence.sessions(for: book.id).count
        let relatedKnowledge = knowledgeEntries.filter { $0.linkedBookID == book.id }
        let linkedHabit = book.linkedHabitID.flatMap { id in habits.first(where: { $0.id == id }) }
        let linkedGoal = book.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id }) }

        return MacInspectorShell(
            title: "تفاصيل الكتاب",
            subtitle: book.status.title,
            systemImage: book.status.systemImage,
            onClose: { withAnimation(.snappy) { showsInspector = false } }
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title)
                        .font(AppTypography.sectionTitle)
                    if !book.author.isEmpty {
                        Text(book.author)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                if let total = book.totalPages, total > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("ص \(book.currentPage) من \(total)")
                                .font(.caption.monospacedDigit().weight(.bold))
                            Spacer()
                            Text("\(Int((book.completionFraction * 100).rounded()))٪")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(theme.colorIdentity.accent)
                        }
                        ProgressBar(fraction: book.completionFraction, tint: theme.colorIdentity.accent, height: 6)
                    }
                    .appCard(padding: 12)
                }

                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("جلسات القراءة", value: "\(sessionsCount)")
                    LabeledContent("الفوائد والاقتباسات", value: "\(relatedKnowledge.count)")
                    if let linkedHabit {
                        LabeledContent("العادة المرتبطة", value: linkedHabit.name)
                    }
                    if let linkedGoal {
                        LabeledContent("الهدف المرتبط", value: linkedGoal.title)
                    }
                }
                .font(.caption)
                .appCard(padding: 12)

                HStack(spacing: AppSpacing.sm) {
                    Button("تسجيل قراءة") { sessionBook = book }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("اقتباس") {
                        prefilledKnowledgeBookID = book.id
                        showsAddKnowledgeSheet = true
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                HStack(spacing: AppSpacing.sm) {
                    Button("تعديل") { editingBook = book }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("حذف", role: .destructive) {
                        LibraryPersistence.deleteBookRecord(id: book.id)
                        reloadAll()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(AppSpacing.md)
        }
    }

    private func courseInspector(_ course: LearningCourse) -> some View {
        let linkedGoal = course.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id }) }
        let linkedHabit = course.linkedHabitID.flatMap { id in habits.first(where: { $0.id == id }) }

        return MacInspectorShell(
            title: "تفاصيل الدورة",
            subtitle: course.status.title,
            systemImage: course.status.systemImage,
            onClose: { withAnimation(.snappy) { showsInspector = false } }
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(course.title)
                        .font(AppTypography.sectionTitle)
                    if !course.skillName.isEmpty || !course.provider.isEmpty {
                        Text([course.skillName, course.provider].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                if !course.lessons.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(course.completedLessonsCount) من \(course.lessons.count) دروس")
                                .font(.caption.monospacedDigit().weight(.bold))
                            Spacer()
                            Text("\(Int((course.completionFraction * 100).rounded()))٪")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(theme.colorIdentity.accent)
                        }
                        ProgressBar(fraction: course.completionFraction, tint: theme.colorIdentity.accent, height: 6)
                    }
                    .appCard(padding: 12)
                }

                if linkedGoal != nil || linkedHabit != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if let linkedGoal {
                            LabeledContent("الهدف", value: linkedGoal.title)
                        }
                        if let linkedHabit {
                            LabeledContent("العادة", value: linkedHabit.name)
                        }
                    }
                    .font(.caption)
                    .appCard(padding: 12)
                }

                Button("إدارة الدروس") { detailCourse = course }
                    .buttonStyle(PrimaryButtonStyle())

                HStack(spacing: AppSpacing.sm) {
                    Button("تعديل") { editingCourse = course }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("حذف", role: .destructive) {
                        LearningKnowledgeStore.deleteCourse(id: course.id)
                        reloadAll()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(AppSpacing.md)
        }
    }

    private func knowledgeInspector(_ entry: KnowledgeEntry) -> some View {
        let bookTitle = entry.linkedBookID.flatMap { id in books.first(where: { $0.id == id })?.title }
        let courseTitle = entry.linkedCourseID.flatMap { id in courses.first(where: { $0.id == id })?.title }
        let goalTitle = entry.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id })?.title }

        return MacInspectorShell(
            title: "تفاصيل المعرفة",
            subtitle: entry.kind.title,
            systemImage: entry.kind.systemImage,
            onClose: { withAnimation(.snappy) { showsInspector = false } }
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if !entry.title.isEmpty {
                    Text(entry.title)
                        .font(AppTypography.sectionTitle)
                }

                Text(entry.content)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .appCard(padding: 12)

                VStack(alignment: .leading, spacing: 6) {
                    if let page = entry.sourcePage {
                        LabeledContent("الصفحة", value: "ص \(page)")
                    }
                    if let bookTitle {
                        LabeledContent("الكتاب", value: bookTitle)
                    }
                    if let courseTitle {
                        LabeledContent("الدورة", value: courseTitle)
                    }
                    if let goalTitle {
                        LabeledContent("الهدف", value: goalTitle)
                    }
                    if !entry.tags.isEmpty {
                        LabeledContent("الوسوم", value: entry.tags.map { "#\($0)" }.joined(separator: " "))
                    }
                }
                .font(.caption)
                .appCard(padding: 12)

                Button("حذف البطاقة", role: .destructive) {
                    LearningKnowledgeStore.deleteKnowledge(id: entry.id)
                    reloadAll()
                }
                .font(.caption)
                .foregroundStyle(AppColors.danger)
                .buttonStyle(.borderless)
            }
            .padding(AppSpacing.md)
        }
    }
    #endif

    private func reloadAll() {
        books = LibraryPersistence.loadBooks()
        courses = LearningKnowledgeStore.loadCourses()
        knowledgeEntries = LearningKnowledgeStore.loadKnowledge()
    }
}

private struct AddEditLibraryBookSheet: View {
    @Environment(\.dismiss) private var dismiss

    let book: LibraryBook?
    let habits: [Habit]
    let goals: [Goal]
    let onSave: () -> Void

    @State private var title: String
    @State private var author: String
    @State private var totalPagesText: String
    @State private var currentPageText: String
    @State private var status: BookReadingStatus
    @State private var linkedHabitID: UUID?
    @State private var linkedGoalID: UUID?

    init(book: LibraryBook? = nil, habits: [Habit], goals: [Goal], onSave: @escaping () -> Void) {
        self.book = book
        self.habits = habits
        self.goals = goals
        self.onSave = onSave
        _title = State(initialValue: book?.title ?? "")
        _author = State(initialValue: book?.author ?? "")
        _totalPagesText = State(initialValue: book?.totalPages.map(String.init) ?? "")
        _currentPageText = State(initialValue: book.map { String($0.currentPage) } ?? "0")
        _status = State(initialValue: book?.status ?? .reading)
        _linkedHabitID = State(initialValue: book?.linkedHabitID)
        _linkedGoalID = State(initialValue: book?.linkedGoalID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("بيانات الكتاب") {
                    TextField("عنوان الكتاب", text: $title)
                    TextField("المؤلف (اختياري)", text: $author)
                    Picker("الحالة", selection: $status) {
                        ForEach(BookReadingStatus.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                }

                Section("الصفحات") {
                    TextField("الصفحة الحالية", text: $currentPageText)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                    TextField("إجمالي الصفحات (اختياري)", text: $totalPagesText)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }

                if !habits.isEmpty || !goals.isEmpty {
                    Section("الربط بالنظام") {
                        if !habits.isEmpty {
                            Picker("عادة قراءة مرتبطة", selection: $linkedHabitID) {
                                Text("بدون ربط").tag(UUID?.none)
                                ForEach(habits) { habit in
                                    Text(habit.name).tag(UUID?.some(habit.id))
                                }
                            }
                        }
                        if !goals.isEmpty {
                            Picker("هدف مرتبط", selection: $linkedGoalID) {
                                Text("بدون ربط").tag(UUID?.none)
                                ForEach(goals) { goal in
                                    Text(goal.title).tag(UUID?.some(goal.id))
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(book == nil ? "كتاب جديد" : "تعديل الكتاب")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        saveBook()
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveBook() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let current = max(0, Int(currentPageText) ?? 0)
        let total = Int(totalPagesText).flatMap { $0 > 0 ? $0 : nil }
        var item = book ?? LibraryBook(title: cleanTitle)
        item.title = cleanTitle
        item.author = author.trimmingCharacters(in: .whitespacesAndNewlines)
        item.status = status
        item.currentPage = current
        item.totalPages = total
        item.linkedHabitID = linkedHabitID
        item.linkedGoalID = linkedGoalID
        LibraryPersistence.upsertBook(item)
    }
}

private struct QuickLibrarySessionSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let book: LibraryBook
    let linkedHabit: Habit?
    let onSave: () -> Void

    @State private var pagesReadText = "10"
    @State private var durationMinutesText = "15"

    var body: some View {
        NavigationStack {
            Form {
                Section(book.title) {
                    TextField("عدد الصفحات المقروءة", text: $pagesReadText)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                    TextField("مدة الجلسة (بالدقائق)", text: $durationMinutesText)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
            }
            .formStyle(.grouped)
            .navigationTitle("تسجيل جلسة قراءة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let pages = max(0, Int(pagesReadText) ?? 0)
                        let minutes = max(0, Int(durationMinutesText) ?? 0)
                        let fromPage = book.currentPage + 1
                        let toPage = book.currentPage + pages
                        _ = ActivityProgressEngine.recordReadingSession(
                            bookID: book.id,
                            habit: linkedHabit,
                            pagesRead: pages,
                            fromPage: pages > 0 ? fromPage : nil,
                            toPage: pages > 0 ? toPage : nil,
                            durationSeconds: minutes * 60,
                            isDigital: false,
                            in: context
                        )
                        try? context.save()
                        WidgetSync.refresh(in: context)
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}

private struct AddEditCourseSheet: View {
    @Environment(\.dismiss) private var dismiss

    let course: LearningCourse?
    let habits: [Habit]
    let goals: [Goal]
    let onSave: () -> Void

    @State private var title: String
    @State private var provider: String
    @State private var skillName: String
    @State private var status: LearningCourseStatus
    @State private var linkedGoalID: UUID?
    @State private var linkedHabitID: UUID?

    init(course: LearningCourse? = nil, habits: [Habit], goals: [Goal], onSave: @escaping () -> Void) {
        self.course = course
        self.habits = habits
        self.goals = goals
        self.onSave = onSave
        _title = State(initialValue: course?.title ?? "")
        _provider = State(initialValue: course?.provider ?? "")
        _skillName = State(initialValue: course?.skillName ?? "")
        _status = State(initialValue: course?.status ?? .inProgress)
        _linkedGoalID = State(initialValue: course?.linkedGoalID)
        _linkedHabitID = State(initialValue: course?.linkedHabitID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("بيانات الدورة / المهارة") {
                    TextField("عنوان الدورة أو المهارة", text: $title)
                    TextField("المهارة المستهدفة (مثل: SwiftUI)", text: $skillName)
                    TextField("المنصة أو المدرب (اختياري)", text: $provider)
                    Picker("الحالة", selection: $status) {
                        ForEach(LearningCourseStatus.allCases) { s in
                            Text(s.title).tag(s)
                        }
                    }
                }
                if !goals.isEmpty || !habits.isEmpty {
                    Section("الربط") {
                        if !goals.isEmpty {
                            Picker("هدف مرتبط", selection: $linkedGoalID) {
                                Text("بدون ربط").tag(UUID?.none)
                                ForEach(goals) { goal in
                                    Text(goal.title).tag(UUID?.some(goal.id))
                                }
                            }
                        }
                        if !habits.isEmpty {
                            Picker("عادة تعلّم مرتبطة", selection: $linkedHabitID) {
                                Text("بدون ربط").tag(UUID?.none)
                                ForEach(habits) { habit in
                                    Text(habit.name).tag(UUID?.some(habit.id))
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(course == nil ? "دورة جديدة" : "تعديل الدورة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        var item = course ?? LearningCourse(title: "")
                        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.provider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.skillName = skillName.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.status = status
                        item.linkedGoalID = linkedGoalID
                        item.linkedHabitID = linkedHabitID
                        LearningKnowledgeStore.upsertCourse(item)
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct CourseDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State var course: LearningCourse
    let onSave: () -> Void
    @State private var newLessonTitle = ""

    var body: some View {
        NavigationStack {
            List {
                Section("إضافة درس جديد") {
                    HStack {
                        TextField("عنوان الدرس", text: $newLessonTitle)
                        Button("إضافة") {
                            let clean = newLessonTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            course.lessons.append(LearningLesson(title: clean))
                            LearningKnowledgeStore.upsertCourse(course)
                            newLessonTitle = ""
                            onSave()
                        }
                        .disabled(newLessonTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("الدروس (\(course.completedLessonsCount)/\(course.lessons.count))") {
                    if course.lessons.isEmpty {
                        Text("لا توجد دروس بعد.")
                            .foregroundStyle(AppColors.secondaryText)
                    } else {
                        ForEach(course.lessons) { lesson in
                            Button {
                                if let updated = ActivityProgressEngine.toggleLearningLesson(lesson.id, in: course.id).course {
                                    course = updated
                                    onSave()
                                }
                            } label: {
                                HStack {
                                    Image(systemName: lesson.isCompleted ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(lesson.isCompleted ? AppColors.emerald : AppColors.secondaryText)
                                    Text(lesson.title)
                                        .strikethrough(lesson.isCompleted)
                                        .foregroundStyle(Color.primary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(course.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }
}

private struct AddKnowledgeEntrySheet: View {
    @Environment(\.dismiss) private var dismiss

    let books: [LibraryBook]
    let courses: [LearningCourse]
    let goals: [Goal]
    let initialBookID: UUID?
    let onSave: () -> Void

    @State private var kind: KnowledgeItemKind = .quote
    @State private var title = ""
    @State private var content = ""
    @State private var pageText = ""
    @State private var tagsText = ""
    @State private var linkedBookID: UUID?
    @State private var linkedCourseID: UUID?
    @State private var linkedGoalID: UUID?

    init(books: [LibraryBook], courses: [LearningCourse], goals: [Goal], initialBookID: UUID?, onSave: @escaping () -> Void) {
        self.books = books
        self.courses = courses
        self.goals = goals
        self.initialBookID = initialBookID
        self.onSave = onSave
        _linkedBookID = State(initialValue: initialBookID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("النوع والمحتوى") {
                    Picker("النوع", selection: $kind) {
                        ForEach(KnowledgeItemKind.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    TextField("عنوان مختصر (اختياري)", text: $title)
                    TextField("النص أو الاقتباس أو الملاحظة", text: $content, axis: .vertical)
                        .lineLimit(3...6)
                    TextField("رقم الصفحة (اختياري)", text: $pageText)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                    TextField("وسوم مفصولة بفاصلة (مثل: إنتاجية، تركيز)", text: $tagsText)
                }

                Section("الربط") {
                    if !books.isEmpty {
                        Picker("الكتاب", selection: $linkedBookID) {
                            Text("بدون ربط").tag(UUID?.none)
                            ForEach(books) { book in
                                Text(book.title).tag(UUID?.some(book.id))
                            }
                        }
                    }
                    if !courses.isEmpty {
                        Picker("الدورة", selection: $linkedCourseID) {
                            Text("بدون ربط").tag(UUID?.none)
                            ForEach(courses) { course in
                                Text(course.title).tag(UUID?.some(course.id))
                            }
                        }
                    }
                    if !goals.isEmpty {
                        Picker("الهدف", selection: $linkedGoalID) {
                            Text("بدون ربط").tag(UUID?.none)
                            ForEach(goals) { goal in
                                Text(goal.title).tag(UUID?.some(goal.id))
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("بطاقة معرفة جديدة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let tags = tagsText
                            .split(whereSeparator: { $0 == "," || $0 == "،" })
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        let entry = KnowledgeEntry(
                            kind: kind,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            content: content.trimmingCharacters(in: .whitespacesAndNewlines),
                            sourcePage: Int(pageText),
                            tags: tags,
                            linkedBookID: linkedBookID,
                            linkedCourseID: linkedCourseID,
                            linkedGoalID: linkedGoalID
                        )
                        LearningKnowledgeStore.upsertKnowledge(entry)
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
