import SwiftUI
import SwiftData

/// صف عادة مضغوط وعالي الوضوح: زر إكمال بلمسة واحدة، سلسلة واضحة، مؤقت للتركيز، وخيار تعويض عند الحاجة.
struct HabitRow: View {
    let habit: Habit
    let isToday: Bool
    var day: DayKey = DayKey.today(calendar: .gregorian())
    var isSelected: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @State private var showsTimer = false
    @State private var showsBookUpdater = false
    @State private var showsPDFReader = false
    @State private var showsSOS = false
    @State private var showsDetailReport = false
    @State private var showsAdhkar = false

    var body: some View {
        let done = habit.isCompleted(on: day)
        let streak = habit.currentStreak()
        let isViewingToday = day == DayKey.today(calendar: .gregorian())
        let atRisk = isViewingToday && isToday && !done && habit.isAtRisk()
        let paused = habit.isPaused(on: day)
        let smartProfile = HabitSmartPersistence.profile(for: habit.id)
        let habitKind = HabitProgressService.kind(for: habit.id, in: context)
        let isRecoveryHabit = smartProfile.executionMode == .recovery || habitKind == .negative
        let isAdhkarHabit = smartProfile.executionMode == .adhkar || AdhkarPeriod.isAdhkarHabit(name: habit.name)

        HStack(spacing: AppSpacing.sm) {
            if isToday {
                HabitCheckControl(habit: habit, done: done, day: day)
            } else {
                ZStack {
                    Circle()
                        .fill(AppColors.secondarySurface)
                        .frame(width: 28, height: 28)
                    Image(systemName: paused ? "pause.fill" : "moon.zzz")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                .frame(width: 44, height: 44)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(habit.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isToday ? (done ? AppColors.secondaryText : Color.primary) : Color.secondary)
                        .strikethrough(isToday && done, color: AppColors.secondaryText)
                        .lineLimit(1)

                    if let timeText = formattedReminderTime {
                        Text(timeText)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                if isToday {
                    HabitCountCaption(habit: habit, day: day)
                }

                HStack(spacing: 8) {
                    if streak > 0 {
                        Label(ArabicCount.streakDays(streak), systemImage: "flame.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                    }

                    if paused {
                        Label("متوقفة مؤقتاً", systemImage: "pause.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                            .lineLimit(1)
                    } else if !isToday {
                        Text(habit.scheduleDescription)
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                    }

                    miniSevenDayDots
                }

                if paused && isViewingToday {
                    Button {
                        resume()
                    } label: {
                        Label("استئناف", systemImage: "play.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(AppColors.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppColors.accent.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .accessibilityLabel("استئناف عادة \(habit.name)")
                }

                if atRisk, let missedDay = habit.lastMissedScheduledDay() {
                    Button {
                        repair(missedDay)
                    } label: {
                        Label(
                            "عوّض \(Weekday.shortName(missedDay.weekday))",
                            systemImage: "arrow.uturn.backward.circle.fill"
                        )
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(AppColors.luminousAmber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .accessibilityLabel("تعويض عادة \(habit.name) يوم \(Weekday.fullName(missedDay.weekday))")
                    .accessibilityHint("يسجّل ذلك اليوم كمنجز ويحافظ على سلسلتك")
                }
            }

            Spacer(minLength: 0)

            if isToday, isViewingToday, isAdhkarHabit {
                Button {
                    showsAdhkar = true
                } label: {
                    Label("الأذكار", systemImage: "moon.stars.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.emerald)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppColors.emerald.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("فتح قائمة الأذكار لعادة \(habit.name)")
            } else if isToday, isViewingToday, isRecoveryHabit {
                Button {
                    showsSOS = true
                } label: {
                    Label("طوارئ", systemImage: "shield.lefthalf.filled")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.emberCoral)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppColors.emberCoral.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("درع التعافي والطوارئ لعادة \(habit.name)")
            } else if isToday, isViewingToday, smartProfile.executionMode == .bookPages {
                HStack(spacing: 4) {
                    if smartProfile.bookConfig.hasPDF && PDFBookStorage.exists(fileName: smartProfile.bookConfig.pdfFileName) {
                        Button {
                            showsPDFReader = true
                        } label: {
                            Label("اقرأ PDF", systemImage: "doc.richtext")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(habit.color)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(habit.color.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        showsBookUpdater = true
                    } label: {
                        Text("ص \(smartProfile.bookConfig.currentPage)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(habit.color)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(habit.color.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else if isToday, isViewingToday, !done, (durationConfig != nil || smartProfile.useOptionalFocusTimer) {
                Button {
                    showsTimer = true
                } label: {
                    Label("مؤقت", systemImage: "timer")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(habit.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(habit.color.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("بدء مؤقت \(habit.name)")
            }

            if theme.visualTheme != .classic && !(done && isToday) {
                GlassIcon(symbol: habit.icon, tint: habit.color, size: 28)
            } else {
                Image(systemName: habit.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(done && isToday ? .white : habit.color)
                    .frame(width: 24, height: 24)
                    .background(
                        done && isToday ? habit.color : habit.color.opacity(0.12),
                        in: Circle()
                    )
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .listRowBackground(rowBackground(done: isToday && done))
        .sensoryFeedback(.selection, trigger: done)
        .contextMenu {
            if isAdhkarHabit {
                Button("فتح قائمة الأذكار", systemImage: "moon.stars.fill") {
                    showsAdhkar = true
                }
            }
            Button("تقرير العادة التفصيلي", systemImage: "chart.bar.doc.horizontal") {
                showsDetailReport = true
            }
            if smartProfile.executionMode == .bookPages {
                Button("تحديث صفحة القراءة", systemImage: "book.pages") {
                    showsBookUpdater = true
                }
                if smartProfile.bookConfig.hasPDF && PDFBookStorage.exists(fileName: smartProfile.bookConfig.pdfFileName) {
                    Button("فتح الكتاب PDF", systemImage: "doc.richtext") {
                        showsPDFReader = true
                    }
                }
            }
            if isRecoveryHabit {
                Button("درع التعافي والطوارئ (SOS)", systemImage: "shield.lefthalf.filled") {
                    showsSOS = true
                }
            }
        }
        .sheet(isPresented: $showsTimer) {
            let mins = durationConfig?.targetCount ?? max(smartProfile.focusTargetMinutes, 10)
            FocusTimerView(habit: habit, targetMinutes: mins)
        }
        .sheet(isPresented: $showsBookUpdater) {
            BookProgressUpdateSheet(habit: habit)
        }
        .sheet(isPresented: $showsPDFReader) {
            PDFBookReaderView(habit: habit)
        }
        .sheet(isPresented: $showsSOS) {
            BadHabitSOSView(habit: habit)
        }
        .sheet(isPresented: $showsDetailReport) {
            PerHabitDetailReportView(habit: habit)
        }
        .sheet(isPresented: $showsAdhkar) {
            AdhkarView(
                initialPeriod: AdhkarPeriod.matchingHabitName(habit.name),
                linkedHabit: habit,
                linkedDay: day
            )
        }
    }

    private var durationConfig: HabitConfig? {
        guard let cfg = HabitProgressService.config(for: habit.id, in: context), cfg.isDuration else {
            return nil
        }
        return cfg
    }

    private var miniSevenDayDots: some View {
        HStack(spacing: 3) {
            ForEach((0..<7).reversed(), id: \.self) { offset in
                let d = day.adding(days: -offset)
                let existed = habit.existed(on: d)
                let scheduled = existed && habit.isScheduled(on: d)
                let completed = existed && habit.isCompleted(on: d)

                Circle()
                    .fill(
                        completed
                            ? habit.color
                            : (scheduled ? habit.color.opacity(0.22) : Color.primary.opacity(0.08))
                    )
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }

    private var formattedReminderTime: String? {
        guard let minutes = habit.reminderMinutes else { return nil }
        var comps = DateComponents()
        comps.hour = minutes / 60
        comps.minute = minutes % 60
        guard let date = Calendar.gregorian().date(from: comps) else { return nil }
        return date.formatted(.dateTime.hour().minute().locale(AppLocale.current))
    }

    private func rowBackground(done: Bool) -> Color {
        if isSelected {
            return AppColors.accent.opacity(0.10)
        }
        if done {
            return habit.color.opacity(0.06)
        }
        return AppColors.cardBackground
    }

    private func resume() {
        habit.resume(on: DayKey.today(calendar: .gregorian()), in: context)
        try? context.save()
        Task { await HabitReminder.refresh(habit: habit) }
    }

    private func repair(_ day: DayKey) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
            _ = ActivityProgressEngine.toggleHabit(habit, on: day, source: "repair", in: context)
        }
        try? context.save()
        Task { await HabitReminder.refresh(habit: habit) }
    }
}
