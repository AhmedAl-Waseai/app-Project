#if os(macOS)
import SwiftUI
import SwiftData
import Foundation

/// بحث سريع شامل على macOS (⌘F) عبر البيانات الموجودة، دون نسخ أو تخزين موازٍ.
struct MacQuickFindView: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.modelContext) private var context

    @Query(sort: \DailyTask.day, order: .reverse) private var tasks: [DailyTask]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var searchFocused: Bool

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var allResults: [MacQuickFindResult] {
        var results: [MacQuickFindResult] = []
        results.append(contentsOf: MacQuickFindEngine.sectionResults())

        results.append(contentsOf: tasks.prefix(200).map { task in
            MacQuickFindResult(
                id: "task.\(task.id.uuidString)",
                kind: .task,
                title: task.title,
                subtitle: task.isDone
                    ? (isEnglish ? "Task · Completed" : "مهمة · مكتملة")
                    : (isEnglish ? "Task · Open" : "مهمة · مفتوحة"),
                systemImage: task.isDone ? "checkmark.circle.fill" : "circle",
                section: .tasks,
                targetID: task.id
            )
        })

        results.append(contentsOf: habits.prefix(200).map { habit in
            MacQuickFindResult(
                id: "habit.\(habit.id.uuidString)",
                kind: .habit,
                title: habit.name,
                subtitle: isEnglish ? "Habit" : "عادة",
                systemImage: "checkmark.circle.fill",
                section: .habits,
                targetID: habit.id
            )
        })

        results.append(contentsOf: goals.prefix(200).map { goal in
            MacQuickFindResult(
                id: "goal.\(goal.id.uuidString)",
                kind: .goal,
                title: goal.title,
                subtitle: goal.isCompleted
                    ? (isEnglish ? "Goal · Completed" : "هدف · مكتمل")
                    : (isEnglish ? "Goal · Active" : "هدف · نشط"),
                systemImage: "target",
                section: .goals,
                targetID: goal.id
            )
        })

        return results
    }

    private var filtered: [MacQuickFindResult] {
        MacQuickFindEngine.filter(allResults, query: query)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                searchField
                Divider().opacity(0.5)
                resultsList
                Divider().opacity(0.5)
                footer
            }
            .frame(width: 620)
            .frame(maxHeight: 520)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(AppColors.cardStroke, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.22), radius: 30, y: 16)
            .padding(.top, 90)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            query = ""
            selectedIndex = 0
            DispatchQueue.main.async { searchFocused = true }
        }
        .onChange(of: query) { _, _ in selectedIndex = 0 }
        .onExitCommand(perform: close)
        .onKeyPress(.downArrow) {
            selectedIndex = CommandPaletteEngine.movedSelection(selectedIndex, delta: 1, count: filtered.count)
            return .handled
        }
        .onKeyPress(.upArrow) {
            selectedIndex = CommandPaletteEngine.movedSelection(selectedIndex, delta: -1, count: filtered.count)
            return .handled
        }
        .onKeyPress(.return) {
            runSelected()
            return .handled
        }
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    private var searchField: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.colorIdentity.accent)

            TextField(isEnglish ? "Search tasks, habits, goals, modules…" : "ابحث في المهام والعادات والأهداف والوحدات…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .medium))
                .focused($searchFocused)
                .onSubmit { runSelected() }

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AppColors.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Clear" : "مسح")
            }

            Text("⌘F")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(AppColors.secondaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(AppColors.secondarySurface, in: Capsule())
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(height: 56)
    }

    private var resultsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if filtered.isEmpty {
                        emptyState
                    } else {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, result in
                            resultRow(result, isSelected: index == selectedIndex)
                                .id(result.id)
                                .onTapGesture { open(result) }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            .onChange(of: selectedIndex) { _, newValue in
                guard filtered.indices.contains(newValue) else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(filtered[newValue].id, anchor: .center)
                }
            }
        }
    }

    private func resultRow(_ result: MacQuickFindResult, isSelected: Bool) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: result.systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isSelected ? theme.colorIdentity.accent : result.section.domainColor)
                .frame(width: 26, height: 26)
                .background(
                    (isSelected ? theme.colorIdentity.accent : result.section.domainColor).opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(result.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(result.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(result.section.title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(result.section.domainColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(result.section.domainColor.opacity(0.10), in: Capsule())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            isSelected ? theme.colorIdentity.accent.opacity(0.14) : Color.clear,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(AppColors.secondaryText)
            Text(isEnglish ? "No results" : "لا توجد نتائج")
                .font(.subheadline.weight(.semibold))
            Text(isEnglish ? "Search by title across your workspace." : "ابحث بالعنوان عبر مساحة عملك.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 42)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Label(isEnglish ? "Move" : "تنقّل", systemImage: "arrow.up.arrow.down")
            Label(isEnglish ? "Open" : "فتح", systemImage: "return")
            Label(isEnglish ? "Close" : "إغلاق", systemImage: "escape")
            Spacer()
            Text(isEnglish ? "\(filtered.count) results" : "\(filtered.count) نتيجة")
                .monospacedDigit()
        }
        .font(.caption2)
        .foregroundStyle(AppColors.secondaryText)
        .padding(.horizontal, AppSpacing.md)
        .frame(height: 34)
    }

    private func runSelected() {
        guard filtered.indices.contains(selectedIndex) else { return }
        open(filtered[selectedIndex])
    }

    private func open(_ result: MacQuickFindResult) {
        shell.showsQuickFind = false

        guard let targetID = result.targetID else {
            router.select(result.section)
            return
        }

        switch result.kind {
        case .task:
            shell.pendingTappedTaskID = targetID
        case .habit:
            shell.pendingTappedHabitID = targetID
        case .goal:
            shell.pendingTappedGoalID = targetID
        case .section:
            break
        }
        router.select(result.section)
    }

    private func close() {
        shell.showsQuickFind = false
        searchFocused = false
    }
}
#endif
