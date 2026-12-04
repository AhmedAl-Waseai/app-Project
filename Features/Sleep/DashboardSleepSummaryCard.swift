import SwiftUI
import SwiftData

/// بطاقة مدمجة في لوحة التحكم تعرض ملخص النوم السابق وموعد النوم المستهدف للتخطيط اليومي،
/// دون اتخاذ أي قرارات تلقائية أو تعديل المهام.
struct DashboardSleepSummaryCard: View {
    let logs: [SleepLog]
    let schedules: [SleepSchedule]
    let onOpenSleep: () -> Void
    let onLogSleep: () -> Void

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var summary: SleepAnalyticsSummary {
        SleepAnalyticsService.summarize(
            logs: logs.map(\.snapshot),
            schedules: schedules.map(\.snapshot)
        )
    }

    var body: some View {
        let targetBed = SleepCalculationService.formattedClock(
            minutes: summary.targetForTonight.targetBedtimeMinutes
        )

        HStack(spacing: 12) {
            Button(action: onOpenSleep) {
                HStack(spacing: 10) {
                    Image(systemName: "moon.stars.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppColors.sleepIndigo)
                        .frame(width: 34, height: 34)
                        .background(AppColors.sleepIndigo.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        if let last = summary.lastNight {
                            Text(isEnglish
                                ? "Last night: \(SleepCalculationService.formattedDuration(last.durationMinutes, isEnglish: true))"
                                : "الليلة الماضية: \(SleepCalculationService.formattedDuration(last.durationMinutes, isEnglish: false))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                            Text(isEnglish
                                ? "Target bedtime tonight: \(targetBed)"
                                : "موعد النوم المستهدف الليلة: \(targetBed)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                        } else {
                            Text(isEnglish ? "Sleep & Recovery" : "النوم والتعافي")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(isEnglish
                                ? "Target bedtime tonight: \(targetBed)"
                                : "موعد النوم المستهدف الليلة: \(targetBed)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onLogSleep) {
                Text(summary.lastNight == nil
                    ? (isEnglish ? "Log" : "تسجيل")
                    : (isEnglish ? "+ Sleep" : "+ نوم"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.sleepIndigo)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppColors.sleepIndigo.opacity(0.13), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: 12)
    }
}
