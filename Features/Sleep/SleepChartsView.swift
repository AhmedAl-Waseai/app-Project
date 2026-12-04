import SwiftUI
import Charts

/// تحليلات ورسوم بيانية تفاعلية للنوم: مدة النوم اليومية، اتجاه الشهر، والتقويم.
struct SleepChartsView: View {
    let logs: [SleepLogSnapshot]
    let schedules: [SleepScheduleSnapshot]
    @Binding var rangeDays: Int

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var dailyPoints: [SleepDailyPoint] {
        SleepAnalyticsService.dailySeries(
            logs: logs,
            schedules: schedules,
            days: rangeDays
        )
    }

    private var calendarDays: [SleepCalendarDay] {
        SleepAnalyticsService.calendarGrid(
            logs: logs,
            schedules: schedules,
            days: 35
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            durationChartCard
            calendarGridCard
        }
    }

    // MARK: - Duration Bar Chart

    private var durationChartCard: some View {
        let averageTargetHours = dailyPoints.isEmpty
            ? 8.0
            : Double(dailyPoints.map(\.targetMinutes).reduce(0, +)) / Double(dailyPoints.count) / 60.0

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label(
                    isEnglish ? "Sleep Duration History" : "سجل مدة النوم",
                    systemImage: "chart.bar.fill"
                )
                .font(AppTypography.rowTitle)
                .foregroundStyle(AppColors.sleepIndigo)

                Spacer()

                Picker("", selection: $rangeDays) {
                    Text(isEnglish ? "7D" : "7 أيام").tag(7)
                    Text(isEnglish ? "30D" : "30 يوماً").tag(30)
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
            }

            if logs.isEmpty {
                Text(isEnglish
                    ? "Log your sleep to see duration trends and target comparisons."
                    : "سجّل نومك لعرض اتجاهات المدة ومقارنتها بالهدف.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
                .padding(.vertical, AppSpacing.md)
            } else {
                Chart {
                    RuleMark(y: .value(isEnglish ? "Target" : "الهدف", averageTargetHours))
                        .foregroundStyle(AppColors.sleepLavender.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))

                    ForEach(dailyPoints) { point in
                        let hours = Double(point.durationMinutes) / 60.0
                        BarMark(
                            x: .value(isEnglish ? "Day" : "اليوم", point.day.rawValue),
                            y: .value(isEnglish ? "Hours" : "الساعات", hours)
                        )
                        .foregroundStyle(
                            !point.hasLog
                                ? AppColors.secondarySurface
                                : (point.metGoal ? AppColors.sleepIndigo : AppColors.sleepLavender.opacity(0.65))
                        )
                        .cornerRadius(4)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.06))
                        AxisValueLabel {
                            if let hrs = value.as(Double.self) {
                                Text("\(Int(hrs))h")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: rangeDays == 7 ? 7 : 6)) { value in
                        AxisValueLabel {
                            if let raw = value.as(String.self), let key = DayKey(rawValue: raw) {
                                Text(rangeDays == 7
                                    ? Weekday.shortName(key.weekday)
                                    : "\(key.day)/\(key.month)")
                                .font(.system(size: 10))
                                .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                }
                .frame(height: 170)

                HStack(spacing: 14) {
                    legendDot(color: AppColors.sleepIndigo, text: isEnglish ? "Goal Met" : "تحقق الهدف")
                    legendDot(color: AppColors.sleepLavender.opacity(0.65), text: isEnglish ? "Below Target" : "أقل من الهدف")
                    legendDot(color: AppColors.sleepLavender, text: isEnglish ? "Target Line" : "خط الهدف", dashed: true)
                }
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
            }
        }
        .appCard()
    }

    // MARK: - 35-Day Calendar View

    private var calendarGridCard: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label(
                    isEnglish ? "35-Day Sleep Calendar" : "تقويم النوم (35 يوماً)",
                    systemImage: "calendar"
                )
                .font(AppTypography.rowTitle)
                .foregroundStyle(AppColors.sleepIndigo)
                Spacer()
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(calendarDays) { item in
                    VStack(spacing: 2) {
                        Text("\(item.day.day)")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(item.durationMinutes == nil ? AppColors.secondaryText : .white)

                        if let mins = item.durationMinutes {
                            Text(String(format: "%.1f", Double(mins) / 60.0))
                                .font(.system(size: 9, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(
                        calendarCellColor(for: item),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .accessibilityLabel("\(item.day.rawValue): \(item.durationMinutes.map { SleepCalculationService.formattedDuration($0, isEnglish: isEnglish) } ?? (isEnglish ? "No log" : "غير مسجل"))")
                }
            }
        }
        .appCard()
    }

    private func calendarCellColor(for item: SleepCalendarDay) -> Color {
        guard item.durationMinutes != nil else {
            return AppColors.secondarySurface
        }
        return item.metGoal ? AppColors.sleepIndigo : AppColors.sleepLavender.opacity(0.8)
    }

    private func legendDot(color: Color, text: String, dashed: Bool = false) -> some View {
        HStack(spacing: 4) {
            if dashed {
                Rectangle()
                    .fill(color)
                    .frame(width: 12, height: 2)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }
            Text(text)
        }
    }
}
