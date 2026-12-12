import SwiftUI

/// بطاقة أهم 3 أولويات لليوم — تستخدم `HabitCheckControl` للعادات (لفتح الأذكار والعدّاد والمؤقت)
/// وتوفر قائمة `+` للمهام والعادات مع خيار إزالة التثبيت من الأولويات.
struct DashboardPrioritiesCard: View {
    let items: [DashboardPriorityItemModel]
    let totalCount: Int
    let isBusyDay: Bool
    let today: DayKey
    let selectedID: UUID?
    let habitLookup: (UUID) -> Habit?
    let onToggleItem: (DashboardPriorityItemModel) -> Void
    let onStartHabitTimer: (Habit) -> Void
    let onUnpinItem: (DashboardPriorityItemModel) -> Void
    let onSelectItem: ((DashboardPriorityItemModel) -> Void)?
    let onOpenPlanner: () -> Void
    let onAddPriorityTask: () -> Void
    let onAddPriorityHabit: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                SectionHeader(
                    title: isEnglish ? "Today's Top Priorities" : "أولويات اليوم",
                    systemImage: "flag.fill",
                    tint: DesignTokens.DomainColor.tasks.color,
                    count: items.filter { !$0.isDone }.count > 0 ? items.filter { !$0.isDone }.count : nil
                )

                Spacer(minLength: 4)

                if totalCount > items.count {
                    Button(isEnglish ? "Planner" : "المخطط", action: onOpenPlanner)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.DomainColor.planner.color)
                        .buttonStyle(.plain)
                }

                Menu {
                    Button(
                        isEnglish ? "Priority Task" : "مهمة أولوية",
                        systemImage: "checklist",
                        action: onAddPriorityTask
                    )
                    Button(
                        isEnglish ? "Priority Habit" : "عادة أولوية",
                        systemImage: "repeat",
                        action: onAddPriorityHabit
                    )
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(DesignTokens.DomainColor.tasks.color)
                        .frame(width: 28, height: 28)
                        .background(DesignTokens.DomainColor.tasks.color.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(isEnglish ? "Add to today's priorities" : "إضافة إلى أولويات اليوم")
            }

            if items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isEnglish ? "No top priorities scheduled yet." : "لا توجد أولويات معلّقة حاليًا.")
                        .font(.subheadline.weight(.semibold))
                    Text(isEnglish
                         ? "Add a priority task or habit to keep focus clear."
                         : "أضف مهمة أو عادة كأولوية ليبقى تركيزك واضحًا.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
                .padding(AppSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025),
                    in: RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
                )
            } else {
                VStack(spacing: 6) {
                    ForEach(items) { item in
                        priorityRow(item)
                    }
                }
            }

            if isBusyDay && !items.isEmpty {
                Label(
                    isEnglish
                        ? "Busy Day mode keeps only essential priorities and mini habits."
                        : "وضع اليوم المزدحم يعرض أهم الأولويات والنسخ المصغّرة فقط.",
                    systemImage: "bolt.fill"
                )
                .font(.caption2)
                .foregroundStyle(AppColors.luminousAmber)
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    private func priorityRow(_ item: DashboardPriorityItemModel) -> some View {
        let isSelected = selectedID == item.id
        return HStack(spacing: AppSpacing.sm) {
            if item.kind == .habit, let habit = habitLookup(item.id) {
                HabitCheckControl(habit: habit, done: item.isDone, day: today) {
                    onStartHabitTimer(habit)
                }
            } else {
                CompletionButton(isDone: item.isDone, tint: item.tint, size: 22) {
                    onToggleItem(item)
                }
            }

            Button {
                onSelectItem?(item)
            } label: {
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: item.systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(item.tint)
                        .frame(width: 26, height: 26)
                        .background(item.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(item.isDone ? AppColors.secondaryText : .primary)
                            .strikethrough(item.isDone)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            Text(item.kind == .habit
                                 ? (isEnglish ? "Habit" : "عادة")
                                 : (isEnglish ? "Task" : "مهمة"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(item.tint)

                            if let sub = item.subtitle, !sub.isEmpty {
                                Text("· \(sub)")
                                    .font(.caption2)
                                    .foregroundStyle(item.isOverdue ? AppColors.crimson : AppColors.secondaryText)
                                    .lineLimit(1)
                            }

                            if item.streakDays > 0 {
                                Label("\(item.streakDays)", systemImage: "flame.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.luminousAmber)
                            }
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 8)
        .background(
            isSelected
                ? item.tint.opacity(0.12)
                : Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025),
            in: RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
                .strokeBorder(isSelected ? item.tint.opacity(0.45) : AppColors.cardStroke.opacity(0.6), lineWidth: 0.8)
        }
        .contextMenu {
            if item.isPinned {
                Button(
                    isEnglish ? "Remove from Priorities" : "إزالة من أولويات اليوم",
                    systemImage: "flag.slash"
                ) {
                    onUnpinItem(item)
                }
            }
            Button(
                isEnglish ? "Open Details" : "عرض التفاصيل",
                systemImage: "arrow.up.right.square"
            ) {
                onSelectItem?(item)
            }
        }
    }
}
