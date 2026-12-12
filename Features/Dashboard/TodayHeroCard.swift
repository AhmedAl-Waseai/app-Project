import SwiftUI

/// بطاقة اليوم الرئيسية: أرقام واضحة كبيرة، حلقة إنجاز، وشريط إيقاع آخر 7 أيام بهوية «ضباب الواحة والصنوبر العميق».
struct TodayHeroCard: View {
    let habitProgress: DailyProgress
    let taskProgress: TaskProgress
    var weekDays: [DaySummary] = []
    var streakDays: Int = 0
    var date: Date = .now

    struct DaySummary: Identifiable {
        let day: DayKey
        let done: Int
        let total: Int
        var id: String { day.rawValue }
        var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    }

    private var done: Int { habitProgress.done + taskProgress.done }
    private var total: Int { habitProgress.total + taskProgress.total }
    private var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    private var remaining: Int { max(total - done, 0) }
    private var percent: Int { Int((fraction * 100).rounded()) }
    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var ringTint: Color {
        if total > 0 && remaining == 0 { return AppColors.emerald }
        return AppColors.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            // Top bar: Greeting + Streak pill
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(date, format: .dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.current))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .textCase(.uppercase)

                    Text(greeting)
                        .font(AppTypography.sectionTitle)
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 0)

                if streakDays > 0 {
                    Label(
                        isEnglish ? "\(streakDays)d" : ArabicCount.streakDays(streakDays),
                        systemImage: "flame.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.luminousAmber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(AppColors.luminousAmber.opacity(0.25), lineWidth: 0.75)
                    }
                }
            }

            // Editorial Metric + Progress Ring
            HStack(alignment: .center, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isEnglish ? "TODAY'S PROGRESS" : "تقدّم اليوم")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.secondaryText)

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(done)")
                            .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                        Text("/\(total)")
                            .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Text(statusLine)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(remaining == 0 && total > 0 ? AppColors.emerald : AppColors.accent)
                }

                Spacer(minLength: 0)

                CountdownRing(
                    progress: fraction,
                    tint: ringTint,
                    lineWidth: 7,
                    centerValue: "\(percent)٪"
                )
                .frame(width: 68, height: 68)
            }

            // 7-Day Rhythm Strip
            if !weekDays.isEmpty {
                HStack(spacing: 6) {
                    ForEach(weekDays) { item in
                        let isToday = item.day == DayKey.today(calendar: .gregorian())
                        let hasActivity = item.done > 0
                        VStack(spacing: 4) {
                            Text(Weekday.shortName(item.day.weekday).prefix(2))
                                .font(.system(size: 10, weight: isToday ? .bold : .medium))
                                .foregroundStyle(isToday ? AppColors.accent : AppColors.secondaryText)

                            Text("\(item.done)")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(hasActivity ? .white : AppColors.secondaryText)
                                .frame(maxWidth: .infinity)
                                .frame(height: 28)
                                .background(
                                    hasActivity
                                        ? AppColors.accent.opacity(max(0.45, item.fraction))
                                        : AppColors.secondarySurface,
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .overlay {
                                    if isToday {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(AppColors.accent, lineWidth: 1.5)
                                    }
                                }
                        }
                    }
                }
            }

            HStack(spacing: AppSpacing.sm) {
                statChip(
                    title: isEnglish ? "Habits" : "العادات",
                    systemImage: "checkmark.circle.fill",
                    done: habitProgress.done,
                    total: habitProgress.total,
                    tint: AppColors.brightTeal
                )
                statChip(
                    title: isEnglish ? "Tasks" : "المهام",
                    systemImage: "checklist",
                    done: taskProgress.done,
                    total: taskProgress.total,
                    tint: AppColors.electricIndigo
                )
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if theme.visualTheme == .classic {
                ZStack {
                    AppColors.cardBackground
                    AppGradient.oasisBackdrop
                }
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.hero, style: .continuous))
            }
        }
        .modifier(HeroThemeModifier())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(greeting). إنجاز اليوم \(done) من \(total). \(statusLine)")
    }

    @Environment(AppTheme.self) private var theme

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: date)
        if isEnglish {
            switch hour {
            case 5..<12:  return "Good Morning"
            case 12..<17: return "Good Afternoon"
            case 17..<22: return "Good Evening"
            default:      return "Quiet Night"
            }
        }
        switch hour {
        case 5..<12:  return "صباح الخير"
        case 12..<17: return "نهارك سعيد"
        case 17..<22: return "مساء الخير"
        default:      return "ليلة هادئة"
        }
    }

    private var statusLine: String {
        if isEnglish {
            if total == 0 { return "Start by adding your first habit or task" }
            if remaining == 0 { return "All done for today, well done!" }
            return "\(remaining) of \(total) left to close the loop"
        }
        if total == 0 { return "ابدأ بإضافة أول عادة أو مهمة" }
        if remaining == 0 { return "أنجزت كل شيء اليوم، أحسنت!" }
        return "متبقٍ \(remaining) لإغلاق حلقة اليوم"
    }

    private func statChip(title: String, systemImage: String, done: Int, total: Int, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption2)
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
            Text("\(done)/\(total)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .appControlSurface(shape: Capsule(), tint: tint)
    }
}

private struct HeroThemeModifier: ViewModifier {
    @Environment(AppTheme.self) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme.visualTheme == .classic {
            content
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.hero, style: .continuous)
                        .strokeBorder(AppColors.accent.opacity(0.18), lineWidth: 1)
                }
                .shadow(color: AppColors.accent.opacity(0.06), radius: 12, x: 0, y: 4)
        } else {
            content
                .appCard(padding: 0, cornerRadius: 30)
        }
    }
}
