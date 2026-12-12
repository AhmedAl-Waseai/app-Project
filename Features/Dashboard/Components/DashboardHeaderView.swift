import SwiftUI

/// ترويسة لوحة اليوم وشريط القياس المضغوط — توازن بين الكثافة العالية والوضوح على iPhone وmacOS.
struct DashboardHeaderView: View {
    let greeting: String
    let displayName: String
    let snapshot: DashboardSnapshot
    let bestStreak: Int
    let totalXP: Int
    let gamificationEnabled: Bool
    let isCompact: Bool
    let onToggleBusyDay: () -> Void
    let onOpenSettings: (() -> Void)?
    let onOpenRewards: () -> Void
    let onOpenHabits: () -> Void
    let onQuickAction: (QuickAddTarget) -> Void

    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var greetingTitle: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? greeting : (isEnglish ? "\(greeting), \(trimmed)" : "\(greeting)، \(trimmed)")
    }

    private var stateTint: Color {
        switch snapshot.adaptiveState {
        case .emptyStart: return theme.colorIdentity.accent
        case .busyDay:    return AppColors.luminousAmber
        case .endOfDay:   return AppColors.sleepIndigo
        case .normalDay:  return theme.colorIdentity.accent
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            topTitleRow

            if snapshot.adaptiveState != .emptyStart {
                telemetryStrip
            }

            quickActionsStrip
        }
    }

    private var topTitleRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(Date.now, format: .dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.current))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)

                    DomainBadge(
                        title: snapshot.adaptiveState.title(isEnglish: isEnglish),
                        systemImage: adaptiveStateIcon,
                        tint: stateTint
                    )
                }

                Text(greetingTitle)
                    .font(.system(isCompact ? .title3 : .title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                if bestStreak > 0 || gamificationEnabled {
                    Button(action: onOpenRewards) {
                        HStack(spacing: 5) {
                            if bestStreak > 0 {
                                Label("\(bestStreak)", systemImage: "flame.fill")
                                    .foregroundStyle(AppColors.luminousAmber)
                            }
                            if bestStreak > 0 && gamificationEnabled {
                                Text("·").foregroundStyle(AppColors.secondaryText)
                            }
                            if gamificationEnabled {
                                Label("\(totalXP)", systemImage: "diamond.fill")
                                    .foregroundStyle(theme.colorIdentity.accent)
                            }
                        }
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 9)
                        .frame(minHeight: 32)
                        .background(AppColors.cardBackground, in: Capsule())
                        .overlay { Capsule().strokeBorder(AppColors.cardStroke, lineWidth: 0.8) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEnglish ? "Rewards and streaks" : "المكافآت والسلاسل")
                }

                if snapshot.adaptiveState != .emptyStart {
                    Button(action: onToggleBusyDay) {
                        Label(
                            isEnglish ? "Busy" : "مزدحم",
                            systemImage: snapshot.isBusyDay ? "bolt.fill" : "bolt"
                        )
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(snapshot.isBusyDay ? AppColors.luminousAmber : AppColors.secondaryText)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 32)
                        .background(
                            snapshot.isBusyDay ? AppColors.luminousAmber.opacity(0.15) : AppColors.cardBackground,
                            in: Capsule()
                        )
                        .overlay { Capsule().strokeBorder(AppColors.cardStroke, lineWidth: 0.8) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEnglish ? "Busy Day Mode" : "وضع اليوم المزدحم")
                }

                if let onOpenSettings {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 34, height: 34)
                            .modifier(AppGlassSurface(shape: Circle(), interactive: true))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEnglish ? "Settings" : "الإعدادات")
                }
            }
        }
    }

    @ViewBuilder
    private var telemetryStrip: some View {
        let habitP = snapshot.habitProgress
        let taskP = snapshot.taskProgress
        let planP = snapshot.plannedProgress

        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 6) {
                compactProgressTile(
                    title: isEnglish ? "Habits" : "العادات",
                    icon: "repeat.circle.fill",
                    progress: habitP,
                    tint: DesignTokens.DomainColor.habits.color,
                    note: snapshot.restOrPausedHabitsCount > 0
                        ? (isEnglish ? "\(snapshot.restOrPausedHabitsCount) rest" : "\(snapshot.restOrPausedHabitsCount) راحة")
                        : nil
                )
                compactProgressTile(
                    title: isEnglish ? "Tasks" : "المهام",
                    icon: "checkmark.circle.fill",
                    progress: taskP,
                    tint: DesignTokens.DomainColor.tasks.color,
                    note: nil
                )
                if planP.total > 0 {
                    compactProgressTile(
                        title: isEnglish ? "Planned" : "الخطة",
                        icon: "calendar.day.timeline.left",
                        progress: planP,
                        tint: DesignTokens.DomainColor.planner.color,
                        note: snapshot.workloadLevel.title
                    )
                }
            }
            .appCard(padding: AppSpacing.sm, cornerRadius: AppRadius.card)
        } else {
            HStack(spacing: 8) {
                compactProgressTile(
                    title: isEnglish ? "Habits" : "العادات",
                    icon: "repeat.circle.fill",
                    progress: habitP,
                    tint: DesignTokens.DomainColor.habits.color,
                    note: snapshot.restOrPausedHabitsCount > 0
                        ? (isEnglish ? "\(snapshot.restOrPausedHabitsCount) rest" : "\(snapshot.restOrPausedHabitsCount) راحة")
                        : nil
                )
                compactProgressTile(
                    title: isEnglish ? "Tasks" : "المهام",
                    icon: "checkmark.circle.fill",
                    progress: taskP,
                    tint: DesignTokens.DomainColor.tasks.color,
                    note: nil
                )
                if planP.total > 0 {
                    compactProgressTile(
                        title: isEnglish ? "Planned" : "الخطة",
                        icon: "calendar.day.timeline.left",
                        progress: planP,
                        tint: DesignTokens.DomainColor.planner.color,
                        note: snapshot.workloadLevel.title
                    )
                }

                #if os(macOS)
                if !isCompact {
                    momentumTelemetryTile
                }
                #endif
            }
            .appCard(padding: 10, cornerRadius: AppRadius.card)
        }
    }

    private func compactProgressTile(
        title: String,
        icon: String,
        progress: DailyProgress,
        tint: Color,
        note: String?
    ) -> some View {
        let fraction = progress.total == 0 ? 0.0 : progress.fraction
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(progress.total == 0 ? "0" : "\(progress.done)/\(progress.total)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(progress.isComplete && progress.total > 0 ? AppColors.emerald : tint)
                    .environment(\.layoutDirection, .leftToRight)
            }

            ProgressBar(fraction: fraction, tint: tint, height: 5)

            if let note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 10))
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025),
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    private var momentumTelemetryTile: some View {
        Button(action: onOpenHabits) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.brightTeal)
                    Text(isEnglish ? "Momentum" : "الزخم")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 2)
                    Text("\(snapshot.avgMomentumScore)/100")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.brightTeal)
                        .environment(\.layoutDirection, .leftToRight)
                }

                HStack(spacing: 3) {
                    ForEach(0..<8, id: \.self) { idx in
                        let threshold = Double(idx + 1) / 8.0 * 100.0
                        Capsule()
                            .fill(Double(snapshot.avgMomentumScore) >= threshold - 6 ? AppColors.brightTeal : AppColors.secondarySurface)
                            .frame(height: 5)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025),
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    private var quickActionsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                quickActionChip(
                    title: isEnglish ? "Task" : "مهمة",
                    icon: "checklist",
                    tint: DesignTokens.DomainColor.tasks.color
                ) { onQuickAction(.task) }

                quickActionChip(
                    title: isEnglish ? "Habit" : "عادة",
                    icon: "repeat",
                    tint: DesignTokens.DomainColor.habits.color
                ) { onQuickAction(.habit) }

                quickActionChip(
                    title: isEnglish ? "Goal" : "هدف",
                    icon: "target",
                    tint: DesignTokens.DomainColor.goals.color
                ) { onQuickAction(.goal) }

                quickActionChip(
                    title: isEnglish ? "Finance" : "مالية",
                    icon: "banknote.fill",
                    tint: DesignTokens.DomainColor.finance.color
                ) { onQuickAction(.finance) }

                quickActionChip(
                    title: isEnglish ? "Note" : "معرفة",
                    icon: "book.closed.fill",
                    tint: DesignTokens.DomainColor.library.color
                ) { onQuickAction(.knowledge) }
            }
        }
    }

    private func quickActionChip(
        title: String,
        icon: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .background(tint.opacity(0.10), in: Capsule())
                .overlay { Capsule().strokeBorder(tint.opacity(0.20), lineWidth: 0.75) }
        }
        .buttonStyle(.plain)
    }

    private var adaptiveStateIcon: String {
        switch snapshot.adaptiveState {
        case .emptyStart: return "sparkles"
        case .busyDay:    return "bolt.fill"
        case .endOfDay:   return "moon.stars.fill"
        case .normalDay:  return "sun.max.fill"
        }
    }
}
