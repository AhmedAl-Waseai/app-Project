import SwiftUI
import SwiftData

private enum GroupEditorSheet: Identifiable {
    case add
    case edit(ItemGroup)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let group): group.id.uuidString
        }
    }
}

struct GroupsManagerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme
    @Query(sort: \ItemGroup.sortOrder) private var groups: [ItemGroup]
    @Query private var habits: [Habit]
    @Query private var tasks: [DailyTask]

    @State private var editor: GroupEditorSheet?
    @State private var groupToDelete: ItemGroup?

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("المجموعات")
            .appScreenBackground()
            .tint(theme.colorIdentity.accent)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("تم") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { editor = .add } label: {
                        Label("مجموعة جديدة", systemImage: "plus")
                    }
                }
                #if os(iOS)
                if groups.count > 1 {
                    ToolbarItem(placement: .topBarTrailing) {
                        EditButton()
                    }
                }
                #endif
            }
            .sheet(item: $editor) { sheet in
                switch sheet {
                case .add:
                    GroupEditorView()
                case .edit(let group):
                    GroupEditorView(group: group)
                }
            }
            .confirmationDialog(
                "حذف المجموعة؟",
                isPresented: Binding(
                    get: { groupToDelete != nil },
                    set: { if !$0 { groupToDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: groupToDelete
            ) { group in
                Button("حذف المجموعة", role: .destructive) { delete(group) }
            } message: { group in
                Text(deleteMessage(for: group))
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }

    private var emptyState: some View {
        EmptyStateView(
            title: "لا توجد مجموعات",
            systemImage: "folder",
            description: "أنشئ مجموعات مثل «صباحي» و«عمل» لترتيب عاداتك ومهامك.",
            actionTitle: "إضافة مجموعة",
            action: { editor = .add }
        )
    }

    private var list: some View {
        List {
            ForEach(groups) { group in
                Button { editor = .edit(group) } label: {
                    HStack(spacing: AppSpacing.md) {
                        Image(systemName: group.icon)
                            .foregroundStyle(group.color)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.name)
                                .foregroundStyle(.primary)
                            Text(itemCountText(for: group))
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }

                        Spacer(minLength: 0)

                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("تعديل", systemImage: "pencil") { editor = .edit(group) }
                    Button("حذف", systemImage: "trash", role: .destructive) { groupToDelete = group }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { groupToDelete = group } label: {
                        Label("حذف", systemImage: "trash")
                    }
                }
            }
            .onMove(perform: move)
        }
        .scrollContentBackground(.hidden)
    }

    private func itemCountText(for group: ItemGroup) -> String {
        let habitCount = habits.filter { $0.groupID == group.id }.count
        let taskCount = tasks.filter { $0.groupID == group.id }.count

        var parts: [String] = []
        if habitCount > 0 { parts.append(ArabicCount.habits(habitCount)) }
        if taskCount > 0 { parts.append(ArabicCount.tasks(taskCount)) }
        return parts.isEmpty ? "لا عناصر" : parts.joined(separator: "، ")
    }

    private func deleteMessage(for group: ItemGroup) -> String {
        let habitCount = habits.filter { $0.groupID == group.id }.count
        let taskCount = tasks.filter { $0.groupID == group.id }.count
        let total = habitCount + taskCount

        guard total > 0 else { return "لا توجد عناصر بداخل هذه المجموعة." }
        return "سيتم نقل \(total) عنصر إلى «بدون مجموعة». لن تُحذف عاداتك أو مهامك."
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = groups
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, group) in ordered.enumerated() {
            group.sortOrder = index
        }
        try? context.save()
    }

    private func delete(_ group: ItemGroup) {
        let id = group.id

        for habit in habits where habit.groupID == id {
            habit.groupID = nil
        }
        for task in tasks where task.groupID == id {
            task.groupID = nil
        }

        context.delete(group)
        groupToDelete = nil

        for (index, remaining) in groups.enumerated() where remaining.id != id {
            remaining.sortOrder = index
        }
        try? context.save()
    }
}
