import SwiftUI
import SwiftData

/// ربط المهام بالهدف أو فك ارتباطها منه، مع الحفاظ على مسار واحد للربط.
struct GoalTaskPickerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let goal: Goal

    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query private var links: [GoalTaskLink]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]

    @State private var pendingTransfer: TaskTransfer?
    @State private var showCompletedTasks = false

    private struct TaskTransfer: Identifiable {
        let id = UUID()
        let task: DailyTask
        let fromTitle: String
        let toTitle: String
    }

    private var linkedTaskIDs: Set<UUID> {
        Set(links.lazy.filter { $0.goalID == goal.id }.map(\.taskID))
    }

    private var linkedTasks: [DailyTask] {
        tasks.filter { linkedTaskIDs.contains($0.id) }
    }

    private var availableTasks: [DailyTask] {
        tasks.filter { !linkedTaskIDs.contains($0.id) && (showCompletedTasks || !$0.isDone) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if tasks.isEmpty {
                    EmptyStateView(
                        title: "لا توجد مهام بعد",
                        systemImage: "checklist",
                        description: "أضف مهمة من قسم المهام، ثم اربطها بهدفك."
                    )
                } else {
                    list
                }
            }
            .appScreenBackground()
            .navigationTitle("مهام الهدف")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
            .alert(
                "نقل المهمة إلى هذا الهدف؟",
                isPresented: Binding(
                    get: { pendingTransfer != nil },
                    set: { if !$0 { pendingTransfer = nil } }
                )
            ) {
                Button("نقل المهمة") { confirmTransfer() }
                Button("إلغاء", role: .cancel) { pendingTransfer = nil }
            } message: {
                if let pendingTransfer {
                    Text("ستُنقل «\(pendingTransfer.task.title)» من «\(pendingTransfer.fromTitle)» إلى «\(pendingTransfer.toTitle)».")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 520)
        #endif
    }

    private var list: some View {
        List {
            if !linkedTasks.isEmpty {
                Section {
                    ForEach(linkedTasks) { task in
                        taskRow(task, isLinked: true)
                    }
                } header: {
                    SectionHeader(
                        title: "مرتبطة بالهدف",
                        systemImage: "link",
                        tint: AppColors.success,
                        count: linkedTasks.count
                    )
                }
            }

            Section {
                Toggle("إظهار المهام المنجزة", isOn: $showCompletedTasks.animation(.snappy))
                    .font(.caption)
                    .appListRow()

                ForEach(availableTasks) { task in
                    taskRow(task, isLinked: false)
                }
            } header: {
                SectionHeader(
                    title: "متاحة للربط",
                    systemImage: "plus.circle",
                    count: availableTasks.count
                )
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func taskRow(_ task: DailyTask, isLinked: Bool) -> some View {
        Button {
            toggleLink(task, isLinked: isLinked)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: isLinked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isLinked ? AppColors.success : AppColors.secondaryText)

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)

                    Text(task.isDone ? "منجزة" : task.day.formatted(.relative(presentation: .named)))
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    if !isLinked,
                       let currentGoal = GoalLinkService.goal(for: task, goals: goals, links: links),
                       currentGoal.id != goal.id {
                        Label("مرتبطة بـ: \(currentGoal.title)", systemImage: "arrow.left.arrow.right")
                            .font(.caption2)
                            .foregroundStyle(AppColors.warning)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .appListRow()
        .accessibilityAddTraits(isLinked ? .isSelected : [])
    }

    private func toggleLink(_ task: DailyTask, isLinked: Bool) {
        if isLinked {
            _ = withAnimation(.snappy) {
                GoalLinkService.removeLinks(forTaskID: task.id, from: links, in: context)
            }
            try? context.save()
            return
        }

        if let currentGoal = GoalLinkService.goal(for: task, goals: goals, links: links),
           currentGoal.id != goal.id {
            pendingTransfer = TaskTransfer(
                task: task,
                fromTitle: currentGoal.title,
                toTitle: goal.title
            )
            return
        }

        _ = withAnimation(.snappy) {
            GoalLinkService.setGoal(goal.id, for: task, in: context, links: links)
        }
        try? context.save()
    }

    private func confirmTransfer() {
        guard let transfer = pendingTransfer else { return }
        _ = withAnimation(.snappy) {
            GoalLinkService.setGoal(goal.id, for: transfer.task, in: context, links: links)
        }
        try? context.save()
        pendingTransfer = nil
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    let context = container.mainContext
    let goal = Goal(title: "إتقان التصميم")
    context.insert(goal)
    context.insert(DailyTask(title: "إنهاء الدرس الأول"))
    return GoalTaskPickerView(goal: goal)
        .modelContainer(container)
}
