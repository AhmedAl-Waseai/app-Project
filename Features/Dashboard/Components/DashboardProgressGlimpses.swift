import SwiftUI

/// لمحات التقدم والتكيف: الهدف (مع إكمال المهمة المرتبطة مباشرًة)، النوم، المالية (+ دخل / - مصروف)،
/// الرؤى الأسبوعية والمواعيد النهائية والمكافآت، وتخفيف/ختام اليوم.
struct DashboardGoalGlimpseCard: View {
    let glimpse: DashboardGoalGlimpse?
    let activeGoalsCount: Int
    let maxLinkedTasks: Int
    let onOpenGoals: () -> Void
    let onNewGoal: () -> Void
    let onToggleLinkedTask: (UUID) -> Void
    var onTogglePinMainGoal: ((UUID, Bool) -> Void)? = nil

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Goal Progress" : "تقدّم الهدف",
                    systemImage: "target",
                    tint: DesignTokens.DomainColor.goals.color,
                    count: activeGoalsCount > 0 ? activeGoalsCount : nil
                )
                Spacer(minLength: 4)
                Button(isEnglish ? "All Goals" : "الأهداف", action: onOpenGoals)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DesignTokens.DomainColor.goals.color)
                    .buttonStyle(.plain)
            }

            if let glimpse {
                let tint = glimpse.isTargetOverdue ? AppColors.crimson : DesignTokens.DomainColor.goals.color
                let directPct = Int((((glimpse.directActualProgress ?? glimpse.weightedFraction) * 100)).rounded())

                Button(action: onOpenGoals) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        HStack(spacing: AppSpacing.sm) {
                            CountdownRing(
                                progress: glimpse.directActualProgress ?? glimpse.weightedFraction,
                                tint: tint,
                                lineWidth: 5,
                                centerValue: "\(directPct)٪",
                                centerSubtitle: glimpse.daysRemaining.map {
                                    isEnglish ? "\(abs($0))d" : "\(abs($0)) ي"
                                }
                            )
                            .frame(width: 50, height: 50)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    if glimpse.isPinnedMainGoal {
                                        Image(systemName: "pin.fill")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(tint)
                                    }
                                    Text(glimpse.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Spacer(minLength: 0)
                                    if let onTogglePinMainGoal {
                                        Button {
                                            onTogglePinMainGoal(glimpse.id, !glimpse.isPinnedMainGoal)
                                        } label: {
                                            Image(systemName: glimpse.isPinnedMainGoal ? "pin.slash.fill" : "pin")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(glimpse.isPinnedMainGoal ? tint : AppColors.secondaryText)
                                                .frame(width: 24, height: 24)
                                                .background(AppColors.secondarySurface, in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(glimpse.isPinnedMainGoal
                                            ? (isEnglish ? "Unpin Main Goal" : "إلغاء تثبيت الهدف الرئيسي")
                                            : (isEnglish ? "Pin as Main Goal" : "تثبيت كهدف رئيسي"))
                                    }
                                    DomainBadge(title: glimpse.stateTitle, systemImage: "flag.fill", tint: tint)
                                }

                                Text(glimpse.paceSummary)
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                                    .lineLimit(2)

                                if let reason = glimpse.insufficientDataReason {
                                    Text(reason)
                                        .font(.caption2)
                                        .foregroundStyle(AppColors.luminousAmber)
                                        .lineLimit(2)
                                }
                            }
                        }

                        if let nextMilestone = glimpse.nextMilestoneTitle {
                            Label(
                                isEnglish ? "Next milestone: \(nextMilestone)" : "المرحلة التالية: \(nextMilestone)",
                                systemImage: "arrow.turn.down.left"
                            )
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(tint)
                            .lineLimit(1)
                        }

                        if glimpse.supportLinkedTasksTotal > 0 || glimpse.supportHabitsNeedingRecovery > 0 {
                            HStack(spacing: 10) {
                                if glimpse.supportLinkedTasksTotal > 0 {
                                    Label(
                                        isEnglish
                                            ? "Support tasks: \(glimpse.supportLinkedTasksDone)/\(glimpse.supportLinkedTasksTotal)"
                                            : "مهام مساندة: \(glimpse.supportLinkedTasksDone)/\(glimpse.supportLinkedTasksTotal)",
                                        systemImage: "checklist"
                                    )
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                }
                                if glimpse.supportHabitsNeedingRecovery > 0 {
                                    Label(
                                        isEnglish
                                            ? "\(glimpse.supportHabitsNeedingRecovery) habit needs recovery"
                                            : "\(glimpse.supportHabitsNeedingRecovery) عادة تحتاج تعافيًا",
                                        systemImage: "heart.fill"
                                    )
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.luminousAmber)
                                }
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if !glimpse.pendingLinkedTasks.isEmpty {
                    Divider().opacity(0.6)
                    VStack(spacing: 6) {
                        ForEach(glimpse.pendingLinkedTasks.prefix(maxLinkedTasks)) { task in
                            HStack(spacing: 8) {
                                CompletionButton(
                                    isDone: task.isDone,
                                    tint: task.isOverdue ? AppColors.crimson : tint,
                                    size: 20
                                ) {
                                    onToggleLinkedTask(task.id)
                                }
                                Text(task.title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(isEnglish ? "Linked" : "مرتبطة")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                }
            } else {
                HStack {
                    Text(isEnglish ? "No active goals yet." : "لا توجد أهداف نشطة حاليًا.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                    Button(isEnglish ? "Add Goal" : "إضافة هدف", action: onNewGoal)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.DomainColor.goals.color)
                        .buttonStyle(.plain)
                }
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }
}

/// لمحة النوم والتعافي (تظهر فقط عند توفر بيانات نوم أو جدول نوم).
struct DashboardSleepGlimpseCard: View {
    let glimpse: DashboardSleepGlimpse
    let onOpenSleep: () -> Void
    let onLogSleep: () -> Void

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Sleep & Recovery" : "النوم والتعافي",
                    systemImage: "moon.stars.fill",
                    tint: DesignTokens.DomainColor.sleep.color
                )
                Spacer()
                Button(isEnglish ? "Log" : "تسجيل", action: onLogSleep)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DesignTokens.DomainColor.sleep.color)
                    .buttonStyle(.plain)
            }

            Button(action: onOpenSleep) {
                HStack(spacing: AppSpacing.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isEnglish ? "Last Night" : "الليلة الماضية")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Text(glimpse.lastNightFormatted ?? "—")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isEnglish ? "7-Day Avg" : "متوسط ٧ أيام")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Text(glimpse.weeklyAverageFormatted ?? "—")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(glimpse.isBelowTarget ? AppColors.luminousAmber : DesignTokens.DomainColor.sleep.color)
                    }

                    Spacer(minLength: 4)

                    if let consistency = glimpse.consistencyPercent {
                        DomainBadge(
                            title: "\(consistency)٪",
                            systemImage: "waveform.path.ecg",
                            tint: DesignTokens.DomainColor.sleep.color
                        )
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }
}

/// لمحة المالية مع احترام قفل الخصوصية وإخفاء الأرقام واستعادة زري الدخل والمصروف.
struct DashboardFinanceGlimpseCard: View {
    let glimpse: DashboardFinanceGlimpse
    let onOpenFinance: () -> Void
    let onAddIncome: () -> Void
    let onAddExpense: () -> Void

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Finance" : "المالية",
                    systemImage: "banknote.fill",
                    tint: DesignTokens.DomainColor.finance.color
                )
                Spacer()
                Button(isEnglish ? "Open" : "عرض", action: onOpenFinance)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DesignTokens.DomainColor.finance.color)
                    .buttonStyle(.plain)
            }

            if glimpse.isPrivacyLocked || glimpse.hideAmounts {
                Button(action: onOpenFinance) {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: glimpse.isPrivacyLocked ? "lock.shield.fill" : "eye.slash.fill")
                            .foregroundStyle(DesignTokens.DomainColor.finance.color)
                        Text(glimpse.isPrivacyLocked
                             ? (isEnglish ? "Finance is locked for privacy. Tap to unlock." : "المالية مقفلة للخصوصية. اضغط لفتحها.")
                             : (isEnglish ? "Amounts hidden for privacy." : "الأرقام مخفية للخصوصية."))
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isEnglish ? "Monthly Net" : "الصافي الشهري")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Text(glimpse.netCashFlowText)
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundStyle(glimpse.isPositiveNet ? AppColors.emerald : AppColors.crimson)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button(action: onAddIncome) {
                            Label(isEnglish ? "Income" : "دخل", systemImage: "plus.circle.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColors.emerald)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(AppColors.emerald.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(action: onAddExpense) {
                            Label(isEnglish ? "Expense" : "مصروف", systemImage: "minus.circle.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColors.emberCoral)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(AppColors.emberCoral.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }
}

/// بطاقة الإيقاع الأسبوعي (7 أيام)، المواعيد النهائية، وملخص المكافآت.
struct DashboardInsightsCard: View {
    let snapshot: DashboardSnapshot
    let rewardSummary: RewardSummary?
    let virtualGardenEnabled: Bool
    let isCompact: Bool
    let onOpenHabits: () -> Void
    let onOpenTasks: () -> Void
    let onOpenPlanner: () -> Void
    let onOpenAnalytics: () -> Void
    let onOpenLibrary: () -> Void
    let onOpenRewards: () -> Void

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                weeklyRhythmTile
                deadlinesTile
            }

            if let rewardSummary {
                rewardSummaryRow(rewardSummary)
            }

            quickSpacesRow
        }
    }

    private var weeklyRhythmTile: some View {
        Button(action: onOpenHabits) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "chart.bar.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DesignTokens.DomainColor.habits.color)
                    Text(isEnglish ? "Weekly Rhythm" : "إيقاع الأسبوع")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text("\(snapshot.weeklyCompletionPercent)٪")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(DesignTokens.DomainColor.habits.color)
                }

                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(snapshot.weeklyRhythm) { day in
                        VStack(spacing: 3) {
                            Capsule()
                                .fill(
                                    day.completionRate > 0
                                        ? DesignTokens.DomainColor.habits.color.opacity(max(0.35, day.completionRate))
                                        : AppColors.secondarySurface
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: max(5, CGFloat(day.completionRate) * 32))
                            Text(day.shortLabel)
                                .font(.system(size: 9, weight: day.isToday ? .bold : .medium))
                                .foregroundStyle(day.isToday ? DesignTokens.DomainColor.habits.color : AppColors.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 46, alignment: .bottom)
            }
            .frame(maxWidth: .infinity, minHeight: 102, alignment: .topLeading)
            .appCard(padding: 12, cornerRadius: AppRadius.card)
        }
        .buttonStyle(CardButtonStyle())
    }

    private var deadlinesTile: some View {
        Button(action: onOpenTasks) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.luminousAmber)
                    Text(isEnglish ? "Deadlines" : "المواعيد")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AppColors.secondaryText)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(isEnglish ? "Overdue" : "متأخرة")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                        Text("\(snapshot.overdueTasksCount)")
                            .font(.callout.weight(.bold).monospacedDigit())
                            .foregroundStyle(snapshot.overdueTasksCount > 0 ? AppColors.crimson : AppColors.secondaryText)
                    }
                    HStack {
                        Text(isEnglish ? "Upcoming (7d)" : "قادمة (٧ أيام)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                        Text("\(snapshot.upcomingDeadlinesCount)")
                            .font(.callout.weight(.bold).monospacedDigit())
                            .foregroundStyle(snapshot.upcomingDeadlinesCount > 0 ? DesignTokens.DomainColor.tasks.color : AppColors.secondaryText)
                    }
                }

                Spacer(minLength: 0)

                if let firstDeadline = snapshot.upcomingDeadlineTasks.first {
                    Text(firstDeadline.title)
                        .font(.caption2)
                        .foregroundStyle(firstDeadline.isOverdue ? AppColors.crimson : AppColors.secondaryText)
                        .lineLimit(1)
                } else {
                    Text(isEnglish ? "All clear" : "لا مواعيد معلّقة")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.emerald)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 102, alignment: .topLeading)
            .appCard(padding: 12, cornerRadius: AppRadius.card)
        }
        .buttonStyle(CardButtonStyle())
    }

    private func rewardSummaryRow(_ summary: RewardSummary) -> some View {
        let unlockedCount = summary.badges.filter(\.isUnlocked).count
        return Button(action: onOpenRewards) {
            HStack(spacing: AppSpacing.sm) {
                ZStack {
                    Circle()
                        .fill(AppColors.electricIndigo.opacity(0.14))
                        .frame(width: 36, height: 36)
                    Text("\(summary.level.level)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppColors.electricIndigo)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(isEnglish ? "Level \(summary.level.level) · \(summary.level.title)" : "المستوى \(summary.level.level) · \(summary.level.title)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(summary.totalXP) XP")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(AppColors.electricIndigo)
                    }

                    ProgressBar(fraction: summary.level.progressFraction, tint: AppColors.electricIndigo, height: 4)

                    HStack(spacing: 8) {
                        Label("\(unlockedCount)/\(summary.badges.count)", systemImage: "rosette")
                        if virtualGardenEnabled {
                            Label(summary.gardenStage.title, systemImage: summary.gardenStage.systemImage)
                                .foregroundStyle(AppColors.emerald)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                }
            }
            .appCard(padding: 12, cornerRadius: AppRadius.card)
        }
        .buttonStyle(CardButtonStyle())
    }

    private var quickSpacesRow: some View {
        HStack(spacing: 6) {
            spaceButton(title: isEnglish ? "Planner" : "المخطط", icon: "calendar.day.timeline.left", tint: DesignTokens.DomainColor.planner.color, action: onOpenPlanner)
            spaceButton(title: isEnglish ? "Analytics" : "التحليلات", icon: "chart.bar.xaxis", tint: DesignTokens.DomainColor.analytics.color, action: onOpenAnalytics)
            spaceButton(title: isEnglish ? "Library" : "المكتبة", icon: "books.vertical.fill", tint: DesignTokens.DomainColor.library.color, action: onOpenLibrary)
        }
    }

    private func spaceButton(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
                    .strokeBorder(AppColors.cardStroke, lineWidth: 0.8)
            }
        }
        .buttonStyle(.plain)
    }
}

/// بطاقة التكيف في اليوم المزدحم أو ختام اليوم (بدون تعديل تلقائي على بيانات المستخدم).
struct DashboardAdaptiveActionCard: View {
    let snapshot: DashboardSnapshot
    let onDeferTaskToTomorrow: (DashboardDeferralCandidate) -> Void
    let onOpenPlanner: () -> Void
    let onDisableBusyDay: () -> Void
    var onSaveEveningReview: ((String, String?) -> Void)? = nil

    @State private var eveningNote: String = ""
    @State private var eveningSuggestion: String = ""
    @State private var showsEveningNoteEditor = false

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        switch snapshot.adaptiveState {
        case .busyDay:
            if let proposal = snapshot.rebalanceProposal, !proposal.rescheduleSuggestions.isEmpty {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack {
                        Label(
                            isEnglish ? "Optional Workload Relief" : "تخفيف اختياري لحمل اليوم",
                            systemImage: "wind"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                        Spacer()
                        if snapshot.isBusyDay {
                            Button(isEnglish ? "Exit Busy Mode" : "إنهاء الوضع", action: onDisableBusyDay)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AppColors.secondaryText)
                                .buttonStyle(.plain)
                        }
                    }

                    Text(proposal.summaryText)
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    Button(action: onOpenPlanner) {
                        Label(
                            isEnglish ? "Review Suggestions in Planner" : "مراجعة الاقتراحات في المخطط",
                            systemImage: "calendar.badge.clock"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.luminousAmber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
            }

        case .endOfDay:
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack {
                    Label(
                        isEnglish ? "Evening Wrap-Up" : "ختام اليوم",
                        systemImage: "moon.stars.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DesignTokens.DomainColor.sleep.color)
                    Spacer()
                    Text(isEnglish
                         ? "Done: \(snapshot.habitProgress.done + snapshot.taskProgress.done)"
                         : "المنجز اليوم: \(snapshot.habitProgress.done + snapshot.taskProgress.done)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.emerald)
                }

                if snapshot.deferralCandidates.isEmpty {
                    Text(isEnglish
                         ? "You're clear for the night. Rest well and start fresh tomorrow."
                         : "أنهيت ما يلزم لليوم. استرح جيدًا وابدأ الغد بنشاط.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                } else {
                    Text(isEnglish
                         ? "Remaining items you can gently defer to tomorrow:"
                         : "عناصر متبقية يمكنك تأجيلها للغد باختيارك:")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    ForEach(snapshot.deferralCandidates) { candidate in
                        HStack(spacing: AppSpacing.sm) {
                            Text(candidate.title)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                            Button(isEnglish ? "Defer" : "تأجيل للغد") {
                                onDeferTaskToTomorrow(candidate)
                            }
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(DesignTokens.DomainColor.planner.color)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(DesignTokens.DomainColor.planner.color.opacity(0.12), in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let onSaveEveningReview {
                    Divider().opacity(0.5)
                    if let saved = snapshot.eveningReviewSnapshot {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(AppColors.emerald)
                            Text(isEnglish ? "Evening snapshot saved" : "تم حفظ لقطة ختام اليوم")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColors.emerald)
                            if !saved.userReflectionNote.isEmpty {
                                Text("· \(saved.userReflectionNote)")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                    } else if showsEveningNoteEditor {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField(
                                isEnglish ? "Optional reflection note (no pressure)..." : "ملاحظة تأمل اختيارية لليوم...",
                                text: $eveningNote,
                                axis: .vertical
                            )
                            .font(.caption)
                            .lineLimit(1...3)
                            .padding(8)
                            .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                            TextField(
                                isEnglish ? "Optional gentle start for tomorrow..." : "اقتراح اختياري لبداية الغد...",
                                text: $eveningSuggestion
                            )
                            .font(.caption)
                            .padding(8)
                            .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                            HStack(spacing: 8) {
                                Button(isEnglish ? "Save Evening Snapshot" : "حفظ لقطة المساء") {
                                    let trimmedSuggestion = eveningSuggestion.trimmingCharacters(in: .whitespacesAndNewlines)
                                    onSaveEveningReview(
                                        eveningNote.trimmingCharacters(in: .whitespacesAndNewlines),
                                        trimmedSuggestion.isEmpty ? nil : trimmedSuggestion
                                    )
                                    showsEveningNoteEditor = false
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(DesignTokens.DomainColor.sleep.color, in: Capsule())
                                .buttonStyle(.plain)

                                Button(isEnglish ? "Skip" : "تخطي") {
                                    showsEveningNoteEditor = false
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColors.secondaryText)
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        Button {
                            showsEveningNoteEditor = true
                        } label: {
                            Label(
                                isEnglish ? "Add Evening Reflection Snapshot" : "حفظ خلاصة وملاحظة ختام اليوم",
                                systemImage: "square.and.pencil"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DesignTokens.DomainColor.sleep.color)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)

        case .emptyStart, .normalDay:
            EmptyView()
        }
    }
}
