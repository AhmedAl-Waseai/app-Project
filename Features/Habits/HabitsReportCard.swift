import SwiftUI
import SwiftData

/// بطاقة "تقرير الإنجاز" المختصرة داخل قائمة العادات.
/// تعرض خلاصة الأسبوع وتفتح التقرير الهرمي الكامل.
struct HabitsReportCard: View {
    let report: HabitReport
    var onOpen: () -> Void = {}

    private var weeklyPercent: Int {
        Int((report.last7.fraction * 100).rounded())
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                header

                HStack(alignment: .center, spacing: AppSpacing.lg) {
                    ring
                    stats
                }

                ReportWeekStrip(days: report.last7Days)

                Divider()

                HStack(spacing: AppSpacing.xs) {
                    Text("عرض التقرير الكامل")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.accent)
            }
            .appCard()
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("تقرير الإنجاز. هذا الأسبوع \(weeklyPercent)٪. اليوم \(report.today.done) من \(report.today.total).")
        .accessibilityHint("افتح التقرير الهرمي الكامل")
        .accessibilityAddTraits(.isButton)
    }

    private var header: some View {
        HStack(spacing: AppSpacing.sm) {
            Label("تقرير الإنجاز", systemImage: "chart.bar.xaxis")
                .font(AppTypography.rowTitle)

            Spacer(minLength: AppSpacing.xs)

            if let delta = report.weeklyDelta {
                trendBadge(delta)
            }
        }
    }

    private func trendBadge(_ delta: Double) -> some View {
        let percent = Int((abs(delta) * 100).rounded())
        let isUp = delta >= 0
        let tint = isUp ? AppColors.success : AppColors.warning

        return HStack(spacing: 3) {
            Image(systemName: isUp ? "arrow.up.right" : "arrow.down.right")
            Text(percent == 0 ? "ثابت" : "\(percent)٪")
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(tint)
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 4)
        .background(tint.opacity(0.12), in: Capsule())
        .accessibilityLabel(isUp ? "تحسّن بنسبة \(percent)٪" : "انخفاض بنسبة \(percent)٪")
    }

    private var ring: some View {
        ZStack {
            ProgressRing(
                progress: report.last7.fraction,
                lineWidth: 8,
                tint: AppColors.accent,
                showsPercentage: false
            )

            VStack(spacing: 0) {
                Text("\(weeklyPercent)٪")
                    .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText())
                Text("هذا الأسبوع")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
        .frame(width: 94, height: 94)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("إنجاز آخر سبعة أيام \(weeklyPercent)٪")
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            statRow(
                title: "اليوم",
                value: "\(report.today.done) من \(report.today.total)",
                icon: "sun.max.fill",
                tint: AppPalette.orange.color
            )

            statRow(
                title: "سلسلة حالية",
                value: report.bestStreak == 0 ? "—" : ArabicCount.streakDays(report.bestStreak),
                icon: "flame.fill",
                tint: AppPalette.orange.color
            )

            statRow(
                title: "أقوى يوم",
                value: report.bestWeekday.map { Weekday.fullName($0.weekday) } ?? "—",
                icon: "star.fill",
                tint: AppColors.accent
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statRow(title: String, value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(tint)
                .frame(width: 16)

            Text(title)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            Rectangle()
                .fill(AppColors.cardStroke)
                .frame(height: 1)
                .padding(.horizontal, 2)

            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// شريط الأيام السبعة الأخيرة داخل بطاقة التقرير.
struct ReportWeekStrip: View {
    let days: [ReportDay]

    var body: some View {
        HStack(spacing: AppSpacing.xs) {
            ForEach(days) { day in
                VStack(spacing: 5) {
                    Text(Weekday.shortName(day.weekday))
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .foregroundStyle(.tertiary)

                    ZStack {
                        Circle()
                            .fill(fill(for: day))
                            .frame(width: 18, height: 18)

                        if day.isComplete {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white)
                        } else if day.total > 0 {
                            Circle()
                                .strokeBorder(AppColors.accent.opacity(0.35), lineWidth: 1)
                                .frame(width: 18, height: 18)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel(for: day))
            }
        }
    }

    private func fill(for day: ReportDay) -> Color {
        if day.total == 0 {
            return Color.secondary.opacity(0.08)
        }
        if day.isComplete {
            return AppColors.accent
        }
        if day.isToday && day.done == 0 {
            return AppColors.accent.opacity(0.12)
        }
        return AppColors.accent.opacity(0.25 + 0.45 * day.fraction)
    }

    private func accessibilityLabel(for day: ReportDay) -> String {
        let weekday = Weekday.fullName(day.weekday)
        if day.total == 0 { return "\(weekday): لا عادات مجدولة" }
        return "\(weekday): \(day.done) من \(day.total)"
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    let context = container.mainContext

    let habit = Habit(
        name: "قراءة 20 دقيقة",
        icon: "book.fill",
        colorName: "blue",
        createdAt: Calendar.current.date(byAdding: .day, value: -40, to: .now) ?? .now
    )
    context.insert(habit)

    for offset in [0, 1, 2, 4, 6, 8, 9, 12] {
        if let day = Calendar.current.date(byAdding: .day, value: -offset, to: .now) {
            let log = HabitLog(date: day)
            context.insert(log)
            log.habit = habit
        }
    }

    return HabitsReportCard(report: [habit].report())
        .padding()
        .modelContainer(container)
}
