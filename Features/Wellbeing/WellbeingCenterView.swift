import SwiftUI
import SwiftData

/// مركز الرفاهية وذكاء الإنتاجية: التركيز + التعافي غير العقابي + سجل الأذكار + أنماط النوم (المرحلة 8).
struct WellbeingCenterView: View {
    var showsCloseButton: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var sleepLogs: [SleepLog]

    @State private var focusTitle = ""
    @State private var selectedMinutes = 25
    @State private var focusSessions: [FocusSessionRecord] = WellbeingIntelligenceEngine.loadFocusSessions()
    @State private var adhkarHistory: [AdhkarSessionRecord] = AdhkarHistoryStore.loadAll()

    private let presets = [15, 25, 45, 60]

    private var patterns: [SleepHabitPattern] {
        WellbeingIntelligenceEngine.sleepHabitPatterns(habits: habits, sleepLogs: sleepLogs)
    }

    private var insights: [WellbeingInsight] {
        WellbeingIntelligenceEngine.generateInsights(habits: habits, sleepLogs: sleepLogs)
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

    private var mainContent: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    focusCenterCard
                    insightsCard
                    sleepHabitPatternsCard
                    adhkarAndRecoveryCard
                }
                .appScreenContent(maxWidth: 780)
            }
            .appScreenBackground()
            .appNativeNavigation("مركز الرفاهية والتركيز", displayMode: .inline)
            .toolbar {
                if showsCloseButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("إغلاق") { dismiss() }
                    }
                }
            }
            .onAppear {
                focusSessions = WellbeingIntelligenceEngine.loadFocusSessions()
                adhkarHistory = AdhkarHistoryStore.loadAll()
            }
    }

    private var focusCenterCard: some View {
        let weekMinutes = WellbeingIntelligenceEngine.totalFocusMinutes(lastDays: 7)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label("مركز التركيز", systemImage: "timer")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("أسبوعياً: \(weekMinutes) د")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.colorIdentity.accent)
            }

            TextField("عنوان جلسة التركيز (اختياري)", text: $focusTitle)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { mins in
                    let selected = selectedMinutes == mins
                    Button {
                        selectedMinutes = mins
                    } label: {
                        Text("\(mins) د")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(selected ? .white : AppColors.secondaryText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(selected ? theme.colorIdentity.accent : AppColors.cardBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    _ = ActivityProgressEngine.recordFocusSession(
                        title: focusTitle,
                        durationMinutes: selectedMinutes
                    )
                    focusTitle = ""
                    focusSessions = WellbeingIntelligenceEngine.loadFocusSessions()
                } label: {
                    Label("تسجيل جلسة", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.colorIdentity.accent)
            }

            if !focusSessions.isEmpty {
                Divider()
                ForEach(Array(focusSessions.prefix(3)), id: \.id) { session in
                    HStack {
                        Text(session.title)
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text("\(session.durationMinutes) د · \(session.dayKey)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }

    private var insightsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("استنتاجات مدعومة بالبيانات", systemImage: "sparkles")
                .font(.subheadline.weight(.bold))

            ForEach(insights) { insight in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: insight.systemImage)
                        .foregroundStyle(insight.isPositive ? AppColors.emerald : AppColors.luminousAmber)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(insight.title)
                            .font(.caption.weight(.bold))
                        Text(insight.detail)
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }

    private var sleepHabitPatternsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("أنماط النوم والعادات", systemImage: "moon.stars.fill")
                .font(.subheadline.weight(.bold))

            if patterns.isEmpty {
                Text("سجّل 4 ليالٍ فأكثر مع العادات المجدولة لاكتشاف ارتباط النوم بعاداتك.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(Array(patterns.prefix(4)), id: \.id) { pattern in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pattern.habitName)
                                .font(.caption.weight(.bold))
                            Text("عند الإنجاز: \(pattern.avgSleepWhenDoneMinutes / 60)س \(pattern.avgSleepWhenDoneMinutes % 60)د · عند الفوات: \(pattern.avgSleepWhenMissedMinutes / 60)س \(pattern.avgSleepWhenMissedMinutes % 60)د")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        Spacer()
                        Text("\(pattern.deltaMinutes >= 0 ? "+" : "-")\(abs(pattern.deltaMinutes)) د")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(pattern.deltaMinutes >= 0 ? AppColors.emerald : AppColors.luminousAmber)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }

    private var adhkarAndRecoveryCard: some View {
        let recoveryHabits = habits.filter { HabitSmartPersistence.profile(for: $0.id).executionMode == .recovery }
        let resistedTotal = recoveryHabits.reduce(0) { $0 + BadHabitRecoveryPersistence.recoveryStats(for: $1).urgesResisted }

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("الأذكار والتعافي اللطيف", systemImage: "sun.and.horizon.fill")
                .font(.subheadline.weight(.bold))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("جلسات الأذكار المسجلة")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    Text("\(adhkarHistory.count) جلسة")
                        .font(.headline.monospacedDigit())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("مقاومة الرغبات (بدون عقاب)")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    Text("\(resistedTotal) مرة")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(AppColors.emerald)
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }
}
