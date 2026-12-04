import SwiftUI
import SwiftData

/// نافذة اختيارية لربط العادات القائمة بجدول النوم (ما قبل النوم، الاستيقاظ المبكر، العادات الصباحية).
struct SleepHabitLinkSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var links: [SleepHabitLink]

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var activeHabits: [Habit] {
        habits.filter { !HabitManagementPersistence.isArchived($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                if activeHabits.isEmpty {
                    Text(isEnglish
                        ? "Create a habit first, then optionally link it to your sleep routine."
                        : "أنشئ عادة أولاً في قسم العادات، ويمكنك ربطها اختيارياً بروتين النوم هنا.")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
                } else {
                    Section {
                        ForEach(activeHabits) { habit in
                            let currentRole = links.first(where: { $0.habitID == habit.id })?.role
                            HStack(spacing: AppSpacing.sm) {
                                Image(systemName: habit.icon)
                                    .foregroundStyle(habit.color)
                                    .frame(width: 28, height: 28)
                                    .background(habit.color.opacity(0.12), in: Circle())

                                Text(habit.name)
                                    .font(.subheadline.weight(.medium))

                                Spacer()

                                Menu {
                                    Button(isEnglish ? "Not Linked" : "غير مرتبطة") {
                                        try? SleepStoreService.setHabitLink(habitID: habit.id, role: nil, in: context)
                                    }
                                    Divider()
                                    ForEach(SleepHabitRole.allCases) { role in
                                        Button {
                                            try? SleepStoreService.setHabitLink(habitID: habit.id, role: role, in: context)
                                        } label: {
                                            Label(role.title, systemImage: role.systemImage)
                                        }
                                    }
                                } label: {
                                    Text(currentRole?.title ?? (isEnglish ? "Link" : "ربط"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(currentRole != nil ? AppColors.sleepIndigo : AppColors.secondaryText)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            (currentRole != nil ? AppColors.sleepIndigo.opacity(0.14) : AppColors.secondarySurface),
                                            in: Capsule()
                                        )
                                }
                            }
                        }
                    } footer: {
                        Text(isEnglish
                            ? "Linking habits to sleep is completely optional and helps you track wind-down and morning routines together."
                            : "ربط العادات بالنوم اختياري بالكامل ويساعدك على متابعة روتين ما قبل النوم والعادات الصباحية معاً.")
                    }
                }
            }
            .navigationTitle(isEnglish ? "Sleep & Habits" : "ربط العادات بالنوم")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Done" : "تم") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 420)
        #endif
    }
}
