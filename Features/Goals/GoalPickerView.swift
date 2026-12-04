import SwiftUI
import SwiftData

/// منتقي هدف المهمة.
///
/// يعرض الهدف الحالي بوضوح، ولا ينفّذ نقل مهمة مرتبطة من هدف إلى آخر قبل
/// تأكيد صريح. الاختيار يبقى في المسودة حتى يحفظ المستخدم المهمة.
struct GoalPickerView: View {
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Goal.createdAt) private var goals: [Goal]

    @Binding var assignment: TaskGoalAssignment
    let taskTitle: String

    @State private var pendingTransfer: GoalTransfer?

    private struct GoalTransfer: Identifiable {
        let id = UUID()
        let fromTitle: String
        let toTitle: String
    }

    private var activeGoals: [Goal] {
        goals
            .filter { !$0.isCompleted }
            .sorted { lhs, rhs in
                switch (lhs.targetDate, rhs.targetDate) {
                case let (left?, right?):
                    if left != right { return left < right }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var completedGoals: [Goal] {
        goals
            .filter(\.isCompleted)
            .sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
    }

    private var selectedGoal: Goal? {
        goals.first { $0.id == assignment.selectedGoalID }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header.appListRow()
                }

                Section {
                    noGoalRow
                }

                if !activeGoals.isEmpty {
                    Section {
                        ForEach(activeGoals) { goal in
                            goalRow(goal)
                        }
                    } header: {
                        SectionHeader(
                            title: "أهداف نشطة",
                            systemImage: "target",
                            tint: AppColors.accent,
                            count: activeGoals.count
                        )
                    }
                }

                if !completedGoals.isEmpty {
                    Section {
                        ForEach(completedGoals) { goal in
                            goalRow(goal)
                        }
                    } header: {
                        SectionHeader(
                            title: "أهداف مكتملة",
                            systemImage: "checkmark.seal.fill",
                            tint: AppColors.success,
                            count: completedGoals.count
                        )
                    }
                }

                if goals.isEmpty {
                    Section {
                        Text("لا توجد أهداف بعد. أنشئ هدفاً من قسم المهام أولاً.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                            .appListRow()
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .navigationTitle("هدف المهمة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
            .alert(
                "نقل المهمة إلى هدف آخر؟",
                isPresented: Binding(
                    get: { pendingTransfer != nil },
                    set: { if !$0 { cancelTransfer() } }
                )
            ) {
                Button("نقل المهمة") { confirmTransfer() }
                Button("إلغاء", role: .cancel) { cancelTransfer() }
            } message: {
                if let pendingTransfer {
                    Text("ستُنقل «\(taskTitle)» من «\(pendingTransfer.fromTitle)» إلى «\(pendingTransfer.toTitle)». لن يتغيّر الارتباط المحفوظ قبل حفظ المهمة.")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 560)
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                IconTile(
                    systemImage: assignment.hasChanges ? "arrow.left.arrow.right" : "target",
                    tint: assignment.hasChanges ? AppColors.warning : AppColors.accent
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(assignment.hasChanges ? "الهدف المحدد" : "الهدف الحالي")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    Text(selectedGoal?.title ?? "بدون هدف")
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }

            if assignment.hasChanges {
                Label("سيُثبَّت التغيير عند حفظ المهمة", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(AppColors.warning)
            }
        }
        .appCard()
    }

    private var noGoalRow: some View {
        Button {
            selectGoal(nil)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                IconTile(systemImage: "tray", tint: AppColors.secondaryText, size: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text("بدون هدف")
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(.primary)

                    Text("تبقى المهمة عادية ولا تدخل في تقدّم أي هدف.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }

                Spacer(minLength: 0)

                if assignment.selectedGoalID == nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppColors.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .appListRow()
        .accessibilityAddTraits(assignment.selectedGoalID == nil ? .isSelected : [])
    }

    private func goalRow(_ goal: Goal) -> some View {
        Button {
            selectGoal(goal.id)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                IconTile(
                    systemImage: goal.isCompleted ? "checkmark.seal.fill" : "target",
                    tint: goal.isCompleted ? AppColors.success : AppColors.accent,
                    size: 32
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Text(subtitle(for: goal))
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if assignment.selectedGoalID == goal.id {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppColors.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .appListRow()
        .accessibilityAddTraits(assignment.selectedGoalID == goal.id ? .isSelected : [])
    }

    private func subtitle(for goal: Goal) -> String {
        if goal.isCompleted { return "هدف مكتمل" }

        guard let targetDate = goal.targetDate else {
            return "بدون موعد مستهدف"
        }

        let date = targetDate.formatted(
            .dateTime.day().month(.wide).locale(AppLocale.arabic)
        )

        if goal.isTargetOverdue() {
            return "فات الموعد · \(date)"
        }

        if let days = goal.daysUntilTarget() {
            return "\(date) · \(daysText(days))"
        }

        return date
    }

    private func daysText(_ days: Int) -> String {
        switch days {
        case 0: "اليوم"
        case 1: "متبقي يوم واحد"
        case 2: "متبقي يومان"
        case 3...10: "متبقي \(days) أيام"
        default: "متبقي \(days) يوماً"
        }
    }

    private func selectGoal(_ goalID: UUID?) {
        let outcome = assignment.select(goalID)

        guard case let .confirmationRequired(fromID, toID) = outcome else { return }

        let fromTitle = goals.first { $0.id == fromID }?.title ?? "الهدف الحالي"
        let toTitle = goals.first { $0.id == toID }?.title ?? "الهدف الجديد"
        pendingTransfer = GoalTransfer(fromTitle: fromTitle, toTitle: toTitle)
    }

    private func confirmTransfer() {
        assignment.confirmTransfer()
        pendingTransfer = nil
    }

    private func cancelTransfer() {
        assignment.cancelTransfer()
        pendingTransfer = nil
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    let context = container.mainContext
    context.insert(Goal(title: "إتقان التصميم"))
    context.insert(Goal(title: "قراءة 12 كتاباً"))

    return GoalPickerView(
        assignment: .constant(TaskGoalAssignment(originalGoalID: nil)),
        taskTitle: "إنهاء الدرس الأول"
    )
    .modelContainer(container)
}
