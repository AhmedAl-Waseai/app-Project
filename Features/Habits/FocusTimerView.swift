import SwiftUI
import SwiftData

/// مؤقت تركيز تفاعلي متصل بـ `FocusSessionCoordinator.shared` لتوحيد الجلسة مع `PersistentFocusBar`
/// ويدعم العادات الزمنية (`.duration`) والعادات الاختيارية (مثل الفيديوهات والكتب والتكرار).
struct FocusTimerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    let habit: Habit
    let targetMinutes: Int
    let day: DayKey

    @State private var coordinator = FocusSessionCoordinator.shared
    @State private var incrementOneUnitOnSave: Bool

    private let presets = [5, 15, 25, 45]
    private let smartProfile: SmartHabitProfile

    init(habit: Habit, targetMinutes: Int = 15, day: DayKey = DayKey.today(calendar: .gregorian())) {
        self.habit = habit
        self.targetMinutes = max(targetMinutes, 1)
        self.day = day
        let profile = HabitSmartPersistence.profile(for: habit.id)
        self.smartProfile = profile
        _incrementOneUnitOnSave = State(initialValue: profile.executionMode == .media || profile.executionMode == .repetition)
    }

    private var habitKind: HabitKind {
        HabitProgressService.kind(for: habit.id, in: context)
    }

    private var isPureDurationHabit: Bool {
        smartProfile.executionMode == .duration || (habitKind == .duration && smartProfile.executionMode != .media && smartProfile.executionMode != .bookPages)
    }

    private var unitLabel: String {
        if smartProfile.executionMode == .media {
            return smartProfile.mediaConfig.unitLabel
        }
        let u = HabitProgressService.config(for: habit.id, in: context)?.unit ?? ""
        return u.isEmpty ? smartProfile.executionMode.defaultUnit : u
    }

    private var formattedTime: String {
        let mins = max(0, coordinator.remainingSeconds) / 60
        let secs = max(0, coordinator.remainingSeconds) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: AppSpacing.xl) {
                Spacer()

                VStack(spacing: 6) {
                    Image(systemName: habit.icon)
                        .font(.title2)
                        .foregroundStyle(habit.color)
                        .frame(width: 48, height: 48)
                        .background(habit.color.opacity(0.14), in: Circle())

                    Text(habit.name)
                        .font(AppTypography.sectionTitle)

                    Text("مدة الجلسة: \(coordinator.targetMinutes) دقيقة")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                }

                CountdownRing(
                    progress: coordinator.progress,
                    tint: coordinator.didComplete ? AppColors.emerald : habit.color,
                    lineWidth: 14,
                    centerValue: formattedTime,
                    centerSubtitle: coordinator.didComplete ? "مكتمل" : (!coordinator.isPaused ? "جارٍ التركيز" : "متوقف")
                )
                .frame(width: 210, height: 210)

                HStack(spacing: AppSpacing.xs) {
                    ForEach(presets, id: \.self) { mins in
                        let selected = coordinator.targetMinutes == mins
                        Button {
                            coordinator.setPreset(minutes: mins)
                        } label: {
                            Text("\(mins) د")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? .white : AppColors.secondaryText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(selected ? habit.color : AppColors.secondarySurface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: AppSpacing.md) {
                    Button {
                        withAnimation(.snappy) {
                            coordinator.reset()
                        }
                    } label: {
                        Label("إعادة", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button {
                        withAnimation(.snappy) {
                            coordinator.togglePause()
                        }
                    } label: {
                        Label(
                            !coordinator.isPaused ? "إيقاف مؤقت" : "ابدأ",
                            systemImage: !coordinator.isPaused ? "pause.fill" : "play.fill"
                        )
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        coordinator.addMinutes(5)
                    } label: {
                        Text("+5 د")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                if !isPureDurationHabit && habitKind == .counted {
                    Toggle(isOn: $incrementOneUnitOnSave) {
                        Text("احتساب +1 \(unitLabel.isEmpty ? "وحدة" : unitLabel) عند إنهاء الجلسة")
                            .font(.subheadline.weight(.medium))
                    }
                    .toggleStyle(.switch)
                    .tint(AppColors.emerald)
                    .padding(.horizontal, AppSpacing.lg)
                    .appCard(padding: 12, cornerRadius: 16)
                }

                Button {
                    saveProgressAndClose()
                } label: {
                    Label(
                        isPureDurationHabit
                            ? "إكمال وحفظ \(coordinator.targetMinutes) دقيقة"
                            : (incrementOneUnitOnSave ? "حفظ الوقت وإنجاز +1 \(unitLabel)" : "حفظ وقت الجلسة فقط"),
                        systemImage: "checkmark.circle.fill"
                    )
                    .frame(maxWidth: 300)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppColors.emerald)

                Spacer()
            }
            .padding(AppSpacing.lg)
            .appScreenBackground()
            .appIslandInformationalHeader("مؤقت التركيز", onClose: minimizeOrClose)
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق", action: minimizeOrClose)
                }
            }
            #endif
            .onAppear {
                coordinator.startOrAttach(habit: habit, targetMinutes: targetMinutes, day: day, autoStart: false)
            }
            .onChange(of: coordinator.didComplete) { _, completed in
                if completed {
                    saveProgressAndClose()
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 540)
        #endif
    }

    private func minimizeOrClose() {
        let elapsed = coordinator.totalSeconds - coordinator.remainingSeconds
        if coordinator.isPaused && elapsed <= 0 {
            coordinator.clearSession()
        }
        dismiss()
    }

    private func saveProgressAndClose() {
        coordinator.didComplete = true
        coordinator.finishAndClear(
            in: context,
            habits: habits.isEmpty ? [habit] : habits,
            incrementOneUnitOnSave: incrementOneUnitOnSave
        )
        dismiss()
    }
}
