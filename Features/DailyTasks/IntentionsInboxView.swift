import SwiftUI
import SwiftData

/// صندوق النوايا (Intentions Inbox):
/// يجمع الأفكار والرغبات غير الملزمة قبل تحويلها اختيارياً إلى مهام أو أهداف أو عادات أو قراءة أو تعلّم أو مشاريع،
/// مع منع التكرار والاحتساب المزدوج عند التحويل.
struct IntentionsInboxView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme

    @State private var items: [IntentionItem] = IntentionsInboxStore.loadAll()
    @State private var newTitle: String = ""
    @State private var newNotes: String = ""
    @State private var newCategory: IntentionCategory = .general
    @State private var showsNotesInput: Bool = false
    @State private var selectedFilter: IntentionCategory? = nil
    @State private var showsArchived: Bool = false
    @State private var convertingItem: IntentionItem? = nil

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var filteredItems: [IntentionItem] {
        items.filter { item in
            if item.isArchived != showsArchived { return false }
            if let selectedFilter, item.category != selectedFilter { return false }
            return true
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                headerCard
                quickAddCard
                filterRail

                if filteredItems.isEmpty {
                    emptyStateCard
                } else {
                    LazyVStack(spacing: AppSpacing.sm) {
                        ForEach(filteredItems) { item in
                            intentionRow(item)
                        }
                    }
                }
            }
            .appScreenContent(maxWidth: 820)
        }
        .appScreenBackground()
        .onAppear { reload() }
        .confirmationDialog(
            isEnglish ? "Convert Intention" : "تحويل النية إلى نشاط",
            isPresented: Binding(
                get: { convertingItem != nil },
                set: { if !$0 { convertingItem = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let item = convertingItem {
                ForEach(IntentionConversionKind.allCases) { kind in
                    Button(kind.title(isEnglish: isEnglish)) {
                        convert(item, to: kind)
                        convertingItem = nil
                    }
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {
                    convertingItem = nil
                }
            }
        } message: {
            if let item = convertingItem {
                Text(isEnglish
                     ? "Choose where to place “\(item.title)”. A single linked item will be created with no duplicates."
                     : "اختر نوع النشاط لتحويل «\(item.title)». سيتم إنشاء كيان واحد مرتبط دون تكرار.")
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: AppSpacing.sm) {
            IconTile(systemImage: "lightbulb.fill", tint: AppColors.emerald, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(isEnglish ? "Intentions Inbox" : "صندوق النوايا")
                    .font(AppTypography.sectionTitle)
                Text(isEnglish
                     ? "Uncommitted ideas and wishes — no deadlines, no pressure."
                     : "أفكار ورغبات غير ملزمة — بدون مواعيد مفروضة أو ضغط.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            }
            Spacer(minLength: 4)
            Button {
                withAnimation(.snappy) { showsArchived.toggle() }
            } label: {
                Label(
                    showsArchived
                        ? (isEnglish ? "Active" : "النشطة")
                        : (isEnglish ? "Archived" : "المؤرشفة"),
                    systemImage: showsArchived ? "tray.full" : "archivebox"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.colorIdentity.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.colorIdentity.accent.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    private var quickAddCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: 8) {
                TextField(
                    isEnglish ? "Add an idea or intention..." : "أضف فكرة أو نية جديدة...",
                    text: $newTitle
                )
                .textFieldStyle(.plain)
                .font(.subheadline)
                .submitLabel(.done)
                .onSubmit(addIntention)

                Button {
                    withAnimation(.snappy) { showsNotesInput.toggle() }
                } label: {
                    Image(systemName: "note.text")
                        .font(.subheadline)
                        .foregroundStyle(showsNotesInput ? theme.colorIdentity.accent : AppColors.secondaryText)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Add note" : "إضافة ملاحظة")

                Button(action: addIntention) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                         ? AppColors.secondaryText
                                         : AppColors.emerald)
                }
                .buttonStyle(.plain)
                .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(isEnglish ? "Save intention" : "حفظ النية")
            }

            if showsNotesInput {
                TextField(
                    isEnglish ? "Optional note or context..." : "ملاحظة أو وصف اختياري...",
                    text: $newNotes,
                    axis: .vertical
                )
                .font(.caption)
                .lineLimit(1...3)
                .padding(8)
                .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(IntentionCategory.allCases) { cat in
                        Button {
                            newCategory = cat
                        } label: {
                            Label(cat.title(isEnglish: isEnglish), systemImage: cat.systemImage)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(newCategory == cat ? .white : .primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(newCategory == cat ? AppColors.emerald : AppColors.secondarySurface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    private var filterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button {
                    selectedFilter = nil
                } label: {
                    Text(isEnglish ? "All" : "الكل")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(selectedFilter == nil ? .white : AppColors.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(selectedFilter == nil ? theme.colorIdentity.accent : AppColors.secondarySurface, in: Capsule())
                }
                .buttonStyle(.plain)

                ForEach(IntentionCategory.allCases) { cat in
                    Button {
                        selectedFilter = cat
                    } label: {
                        Label(cat.title(isEnglish: isEnglish), systemImage: cat.systemImage)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(selectedFilter == cat ? .white : AppColors.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(selectedFilter == cat ? theme.colorIdentity.accent : AppColors.secondarySurface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func intentionRow(_ item: IntentionItem) -> some View {
        let isConverted = item.convertedEntityID != nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: item.category.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColors.emerald)
                    .frame(width: 28, height: 28)
                    .background(AppColors.emerald.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    if !item.notes.isEmpty {
                        Text(item.notes)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(2)
                    }

                    HStack(spacing: 8) {
                        Text(item.category.title(isEnglish: isEnglish))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.emerald)

                        Text("·")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)

                        Text(item.createdAt, format: .dateTime.day().month(.abbreviated).locale(AppLocale.current))
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)

                        Text("·")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)

                        Text(item.reviewStatus.title(isEnglish: isEnglish))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isConverted ? AppColors.electricIndigo : AppColors.secondaryText)
                    }
                }

                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                if let convertedKind = item.convertedEntityKind {
                    Label(
                        isEnglish ? "Converted: \(convertedKind.title(isEnglish: true))" : "تم التحويل: \(convertedKind.title(isEnglish: false))",
                        systemImage: "checkmark.seal.fill"
                    )
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.electricIndigo)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppColors.electricIndigo.opacity(0.12), in: Capsule())
                } else {
                    Button {
                        convertingItem = item
                    } label: {
                        Label(isEnglish ? "Convert" : "تحويل إلى...", systemImage: "arrow.triangle.branch")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(theme.colorIdentity.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if item.reviewStatus != .kept {
                        Button {
                            IntentionsInboxStore.keepWithoutConverting(id: item.id)
                            reload()
                        } label: {
                            Text(isEnglish ? "Keep as Idea" : "إبقاء كفكرة")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColors.secondaryText)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(AppColors.secondarySurface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    if item.isArchived { IntentionsInboxStore.restore(id: item.id) } else { IntentionsInboxStore.archive(id: item.id) }
                    reload()
                } label: {
                    Image(systemName: item.isArchived ? "tray.and.arrow.up" : "archivebox")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                        .frame(width: 36, height: 36)
                        .background(AppColors.secondarySurface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.isArchived ? (isEnglish ? "Unarchive" : "استعادة") : (isEnglish ? "Archive" : "أرشفة"))

                Button(role: .destructive) {
                    IntentionsInboxStore.delete(id: item.id)
                    reload()
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(AppColors.crimson)
                        .frame(width: 36, height: 36)
                        .background(AppColors.crimson.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Delete" : "حذف")
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    private var emptyStateCard: some View {
        EmptyStateView(
            title: showsArchived
                ? (isEnglish ? "No Archived Intentions" : "لا توجد نوايا مؤرشفة")
                : (isEnglish ? "Your Intentions Inbox is Clear" : "صندوق النوايا فارغ"),
            systemImage: "lightbulb",
            description: isEnglish
                ? "Capture ideas, books, projects, or wishes here before committing them to a schedule."
                : "أضف هنا أي فكرة أو كتاب أو مشروع تفكر فيه دون فرض موعد أو التزام."
        )
    }

    // MARK: - Actions

    private func reload() {
        items = IntentionsInboxStore.loadAll()
    }

    private func addIntention() {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        _ = IntentionsInboxStore.add(
            title: trimmed,
            notes: newNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            category: newCategory
        )
        newTitle = ""
        newNotes = ""
        showsNotesInput = false
        reload()
    }

    private func convert(_ item: IntentionItem, to kind: IntentionConversionKind) {
        // منع التحويل المكرر لنفس النية
        guard item.convertedEntityID == nil else { return }
        let createdEntityID: UUID

        switch kind {
        case .task:
            let task = DailyTask(title: item.title, day: .now)
            context.insert(task)
            try? context.save()
            createdEntityID = task.id

        case .goal:
            let goal = Goal(title: item.title, details: item.notes)
            context.insert(goal)
            try? context.save()
            createdEntityID = goal.id

        case .project:
            let projectDetails = item.notes.isEmpty ? "مشروع محول من صندوق النوايا" : item.notes
            let goal = Goal(title: item.title, details: projectDetails)
            context.insert(goal)
            try? context.save()
            createdEntityID = goal.id

        case .habit:
            let appearance = HabitIcons.bestMatch(for: item.title)
            let habit = Habit(
                name: item.title,
                icon: appearance?.symbol ?? "repeat",
                colorName: appearance?.colorName ?? "teal",
                targetWeekdays: [1, 2, 3, 4, 5, 6, 7]
            )
            context.insert(habit)
            habit.seedInitialSchedulePeriod(in: context)
            try? context.save()
            createdEntityID = habit.id

        case .reading:
            let book = LibraryBook(
                title: item.title,
                bookDescription: item.notes,
                status: .planned
            )
            LibraryPersistence.upsertBook(book)
            createdEntityID = book.id

        case .learning:
            let course = LearningCourse(
                title: item.title,
                status: .planned
            )
            LearningKnowledgeStore.upsertCourse(course)
            createdEntityID = course.id
        }

        _ = IntentionsInboxStore.markConverted(id: item.id, entityID: createdEntityID, kind: kind)
        reload()
    }
}
