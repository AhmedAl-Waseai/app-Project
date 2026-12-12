import SwiftUI

/// الخط الزمني اليومي في لوحة التحكم:
/// يعرض الأنشطة المجدولة بأوقات فعلية فقط ضمن 5 فترات يومية، مع فتح الفترة الحالية تلقائياً
/// وحفظ حالة الطي/التوسيع لكل فترة بشكل مستقل.
struct DashboardTimelineCard: View {
    let entries: [DashboardTimelineEntry]
    let currentPeriod: DashboardTimelinePeriod
    let onOpenPlanner: () -> Void

    @AppStorage(AppSettingsKeys.dashboardCollapsedTimelinePeriods) private var collapsedPeriodsRaw: String = ""
    @Environment(AppTheme.self) private var theme

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Today's Timeline" : "الخط الزمني لليوم",
                    systemImage: "clock.arrow.2.circlepath",
                    tint: DesignTokens.DomainColor.planner.color,
                    count: entries.isEmpty ? nil : entries.count
                )
                Spacer(minLength: 4)
                Button(isEnglish ? "Planner" : "المخطط", action: onOpenPlanner)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DesignTokens.DomainColor.planner.color)
                    .buttonStyle(.plain)
            }

            if entries.isEmpty {
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(AppColors.secondaryText)
                    Text(isEnglish
                         ? "No time-scheduled activities yet. Only items with real scheduled times appear here."
                         : "لا توجد أنشطة مجدولة بوقت محدد اليوم. تظهر هنا الأنشطة ذات الأوقات الفعلية فقط.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: AppSpacing.xs) {
                    ForEach(DashboardTimelinePeriod.allCases) { period in
                        let periodEntries = entries.filter { $0.period == period }
                        if !periodEntries.isEmpty || period == currentPeriod {
                            periodSection(period: period, periodEntries: periodEntries)
                        }
                    }
                }
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    private func periodSection(period: DashboardTimelinePeriod, periodEntries: [DashboardTimelineEntry]) -> some View {
        let isCollapsed = DashboardTimelinePeriodStore.isCollapsed(period, currentPeriod: currentPeriod)
        let isCurrent = period == currentPeriod

        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    DashboardTimelinePeriodStore.setCollapsed(
                        period,
                        collapsed: !isCollapsed,
                        currentPeriod: currentPeriod
                    )
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: period.systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isCurrent ? theme.colorIdentity.accent : AppColors.secondaryText)

                    Text(period.title(isEnglish: isEnglish))
                        .font(.caption.weight(isCurrent ? .bold : .semibold))
                        .foregroundStyle(isCurrent ? .primary : AppColors.secondaryText)

                    if isCurrent {
                        Text(isEnglish ? "Now" : "الآن")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.colorIdentity.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                    }

                    Spacer(minLength: 4)

                    if !periodEntries.isEmpty {
                        Text("\(periodEntries.count)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Image(systemName: isCollapsed ? "chevron.forward" : "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.secondaryText)
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 8)
                .background(
                    isCurrent ? theme.colorIdentity.accent.opacity(0.06) : AppColors.secondarySurface.opacity(0.5),
                    in: RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(period.title(isEnglish: isEnglish)), \(periodEntries.count)")
            .accessibilityHint(isCollapsed
                               ? (isEnglish ? "Double tap to expand" : "انقر مرتين للتوسيع")
                               : (isEnglish ? "Double tap to collapse" : "انقر مرتين للطي"))

            if !isCollapsed {
                if periodEntries.isEmpty {
                    Text(isEnglish ? "No scheduled items in this period." : "لا توجد أنشطة مجدولة في هذه الفترة.")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 4)
                } else {
                    VStack(spacing: 5) {
                        ForEach(periodEntries) { entry in
                            timelineRow(entry)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 4)
                }
            }
        }
        // قراءة collapsedPeriodsRaw لضمان التحديث الفوري عند تغيير التخزين
        .id("\(period.rawValue)-\(collapsedPeriodsRaw)")
    }

    private func timelineRow(_ entry: DashboardTimelineEntry) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(entry.isDone ? AppColors.emerald : (entry.isNextUpcoming ? theme.colorIdentity.accent : entry.tint))
                .frame(width: 8, height: 8)

            Text(formattedTimeRange(start: entry.startMinute, end: entry.endMinute))
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(entry.isNextUpcoming ? theme.colorIdentity.accent : AppColors.secondaryText)
                .environment(\.layoutDirection, .leftToRight)
                .frame(minWidth: 52, alignment: .leading)

            Text(entry.title)
                .font(.caption.weight(entry.isNextUpcoming ? .bold : .medium))
                .foregroundStyle(entry.isDone ? AppColors.secondaryText : .primary)
                .strikethrough(entry.isDone, color: AppColors.secondaryText)
                .lineLimit(1)

            Spacer(minLength: 4)

            if entry.isNextUpcoming {
                Text(isEnglish ? "Next" : "التالي")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(theme.colorIdentity.accent, in: Capsule())
            } else if entry.isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(AppColors.emerald)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            entry.isNextUpcoming ? theme.colorIdentity.accent.opacity(0.08) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
    }

    private func formattedTimeRange(start: Int, end: Int?) -> String {
        let startStr = formatMinute(start)
        if let end {
            return "\(startStr)–\(formatMinute(end))"
        }
        return startStr
    }

    private func formatMinute(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        let h = m / 60
        let min = m % 60
        return String(format: "%02d:%02d", h, min)
    }
}
