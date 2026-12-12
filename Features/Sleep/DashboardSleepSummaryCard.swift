import SwiftUI
import SwiftData

/// بطاقة مدمجة في لوحة التحكم تعرض ملخص النوم السابق وموعد النوم المستهدف للتخطيط اليومي.
struct DashboardSleepSummaryCard: View {
    @Environment(\.modelContext) private var context
    let logs: [SleepLog]
    let schedules: [SleepSchedule]
    let onOpenSleep: () -> Void
    let onLogSleep: () -> Void
    @State private var loggedUsualFeedback = false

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
                        .foregroundStyle(AppColors.sleepLavender)
                        .frame(width: 34, height: 34)
                        .background(AppColors.sleepIndigo.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        if let last = summary.lastNight {
                            Text(isEnglish
                                ? "Last night: \(SleepCalculationService.formattedDuration(last.durationMinutes, isEnglish: true))"
                                : "النوم والتعافي · \(SleepCalculationService.formattedDuration(last.durationMinutes, isEnglish: false))")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                            Text(isEnglish
                                ? "Target bedtime: \(targetBed)"
                                : "موعد النوم المستهدف: \(targetBed)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                        } else {
                            Text(isEnglish ? "Sleep & Recovery" : "النوم والتعافي")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)

                            Text(isEnglish
                                ? "Target bedtime: \(targetBed)"
                                : "موعد النوم المستهدف: \(targetBed)")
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

            if !hasLoggedToday && !loggedUsualFeedback {
                Button(action: logUsualSleep) {
                    Text(isEnglish ? "Usual" : "نمت كالمعتاد")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.emerald)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(AppColors.emerald.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Button(action: onLogSleep) {
                Text(summary.lastNight == nil
                    ? (isEnglish ? "Log" : "تسجيل")
                    : (isEnglish ? "+ Sleep" : "+ نوم"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppColors.sleepLavender)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(AppColors.sleepIndigo.opacity(0.18), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(AppColors.sleepLavender.opacity(0.32), lineWidth: 0.75)
                    }
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: 14, cornerRadius: 20, glowTint: AppColors.sleepIndigo)
    }

    private var hasLoggedToday: Bool {
        let todayKey = DayKey.today(calendar: .gregorian()).rawValue
        return logs.contains { $0.dayKey == todayKey }
    }

    private func logUsualSleep() {
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let yesterday = today.adding(days: -1)
        let target = summary.targetForLastNight
        let bed = SleepCalculationService.wallClockDate(on: yesterday, minutes: target.targetBedtimeMinutes, calendar: cal)
        let wake = SleepCalculationService.wallClockDate(on: today, minutes: target.targetWakeTimeMinutes, calendar: cal)
        _ = try? ActivityProgressEngine.recordSleepLog(
            bedtime: bed,
            wakeTime: wake,
            qualityRating: nil,
            notes: "",
            source: .manual,
            interruptions: [],
            in: context
        )
        withAnimation(.snappy) { loggedUsualFeedback = true }
    }
}
