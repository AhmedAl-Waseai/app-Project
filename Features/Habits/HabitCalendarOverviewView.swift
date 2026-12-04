import SwiftUI
import SwiftData

/// تقويم شهري تفاعلي ونظرة سنوية شاملة لإنجاز العادات (Phase 06).
struct HabitCalendarOverviewView: View {
    let habits: [Habit]

    @State private var displayedMonth: Date = Date.now
    @State private var selectedDay: DayKey = DayKey.today(calendar: .gregorian())

    private var calendar: Calendar { .gregorian() }

    private var activeHabits: [Habit] {
        habits.filter { !HabitManagementPersistence.isArchived($0.id) }
    }

    private var monthStart: Date {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonth)
        return calendar.date(from: comps) ?? displayedMonth
    }

    private var monthDays: [DayKey?] {
        guard let range = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingEmpty = (firstWeekday - 1 + 7) % 7
        var cells: [DayKey?] = Array(repeating: nil, count: leadingEmpty)

        for dayNum in range {
            if let date = calendar.date(byAdding: .day, value: dayNum - 1, to: monthStart) {
                cells.append(DayKey(date: date, calendar: calendar))
            }
        }
        return cells
    }

    private var selectedYear: Int {
        calendar.component(.year, from: monthStart)
    }

    private var annualMonths: [(month: Int, title: String, progress: DailyProgress)] {
        let today = DayKey.today(calendar: calendar)
        return (1...12).map { month in
            var comps = DateComponents()
            comps.year = selectedYear
            comps.month = month
            comps.day = 1
            let startDate = calendar.date(from: comps) ?? monthStart
            let title = startDate.formatted(.dateTime.month(.abbreviated).locale(AppLocale.current))

            guard let dayRange = calendar.range(of: .day, in: .month, for: startDate) else {
                return (month, title, DailyProgress(done: 0, total: 0))
            }

            var done = 0
            var total = 0
            for dayNum in dayRange {
                if let date = calendar.date(byAdding: .day, value: dayNum - 1, to: startDate) {
                    let key = DayKey(date: date, calendar: calendar)
                    guard key <= today else { continue }
                    let p = activeHabits.dailyProgress(on: key)
                    done += p.done
                    total += p.total
                }
            }
            return (month, title, DailyProgress(done: done, total: total))
        }
    }

    var body: some View {
        #if os(macOS)
        GeometryReader { geo in
            let sizeClass = MacWorkspaceSizeClass(width: geo.size.width)
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    if sizeClass == .compact {
                        monthlyCalendarCard
                        selectedDayCard
                    } else {
                        HStack(alignment: .top, spacing: AppSpacing.lg) {
                            monthlyCalendarCard
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            selectedDayCard
                                .frame(width: sizeClass == .expanded ? 340 : 290, alignment: .topLeading)
                        }
                    }

                    annualOverviewCard
                }
                .appScreenContent(maxWidth: .infinity)
            }
        }
        #else
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            monthlyCalendarCard
            selectedDayCard
            annualOverviewCard
        }
        .appScreenContent(maxWidth: 720)
        #endif
    }

    // MARK: - Monthly Calendar

    private var monthlyCalendarCard: some View {
        let today = DayKey.today(calendar: calendar)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack {
                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.backward")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("الشهر السابق")

                Spacer()

                Text(monthStart, format: .dateTime.month(.wide).year().locale(AppLocale.current))
                    .font(AppTypography.sectionTitle)

                Spacer()

                Button("اليوم") {
                    withAnimation(.snappy) {
                        displayedMonth = .now
                        selectedDay = today
                    }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.forward")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("الشهر التالي")
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Weekday.ordered(), id: \.self) { weekday in
                    Text(Weekday.shortName(weekday))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, isToday: day == today, isSelected: day == selectedDay)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .appCard()
    }

    private func dayCell(_ day: DayKey, isToday: Bool, isSelected: Bool) -> some View {
        let progress = activeHabits.dailyProgress(on: day)
        let date = day.date(in: calendar.timeZone)
        let dayNumber = calendar.component(.day, from: date)
        let isFuture = day > DayKey.today(calendar: calendar)

        let fillColor: Color = {
            if isFuture || progress.total == 0 { return Color.clear }
            if progress.fraction >= 1.0 { return AppColors.emerald.opacity(0.24) }
            if progress.fraction >= 0.5 { return AppColors.brightTeal.opacity(0.18) }
            if progress.done > 0 { return AppColors.luminousAmber.opacity(0.18) }
            return AppColors.secondarySurface
        }()

        return Button {
            withAnimation(.snappy) { selectedDay = day }
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNumber)")
                    .font(.caption.monospacedDigit().weight(isToday ? .bold : .medium))
                    .foregroundStyle(isFuture ? AppColors.secondaryText.opacity(0.5) : .primary)

                if !isFuture && progress.total > 0 {
                    Circle()
                        .fill(progress.isComplete ? AppColors.emerald : (progress.done > 0 ? AppColors.brightTeal : AppColors.secondaryText.opacity(0.3)))
                        .frame(width: 6, height: 6)
                } else {
                    Circle().fill(Color.clear).frame(width: 6, height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(fillColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? AppColors.accent : (isToday ? AppColors.accent.opacity(0.45) : Color.clear),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Selected Day Details

    private var selectedDayCard: some View {
        let date = selectedDay.date(in: calendar.timeZone)
        let scheduled = activeHabits.filter { $0.existed(on: selectedDay) && $0.isScheduled(on: selectedDay) }
        let progress = activeHabits.dailyProgress(on: selectedDay)

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(date, format: .dateTime.weekday(.wide).day().month(.wide).year().locale(AppLocale.current))
                        .font(AppTypography.rowTitle)
                    Text(progress.total == 0 ? "لا توجد عادات مجدولة في هذا اليوم" : "أنجزت \(progress.done) من \(progress.total)")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer()
                if progress.total > 0 {
                    Text("\(Int((progress.fraction * 100).rounded()))٪")
                        .font(.headline.monospacedDigit().weight(.bold))
                        .foregroundStyle(progress.isComplete ? AppColors.emerald : AppColors.accent)
                }
            }

            if !scheduled.isEmpty {
                Divider()
                ForEach(scheduled) { habit in
                    let done = habit.isCompleted(on: selectedDay)
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(done ? habit.color : AppColors.secondaryText)
                        Image(systemName: habit.icon)
                            .font(.caption)
                            .foregroundStyle(habit.color)
                        Text(habit.name)
                            .font(.subheadline)
                            .foregroundStyle(done ? .primary : AppColors.secondaryText)
                        Spacer()
                        Text(done ? "منجزة" : (selectedDay < DayKey.today(calendar: calendar) ? "فائتة" : "متبقية"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(done ? AppColors.emerald : AppColors.secondaryText)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .appCard()
    }

    // MARK: - Annual Overview

    private var annualOverviewCard: some View {
        let months = annualMonths
        let yearDone = months.reduce(0) { $0 + $1.progress.done }
        let yearTotal = months.reduce(0) { $0 + $1.progress.total }
        let yearFraction = yearTotal == 0 ? 0 : Double(yearDone) / Double(yearTotal)

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack {
                Label("النظرة السنوية — \(String(selectedYear))", systemImage: "calendar.badge.clock")
                    .font(AppTypography.rowTitle)
                Spacer()
                Text("\(Int((yearFraction * 100).rounded()))٪")
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppColors.accent)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
                ForEach(months, id: \.month) { item in
                    let pct = Int((item.progress.fraction * 100).rounded())
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.title)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                            Text(item.progress.total == 0 ? "—" : "\(pct)٪")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        ProgressBar(
                            fraction: item.progress.fraction,
                            tint: item.progress.fraction >= 0.8 ? AppColors.emerald : AppColors.brightTeal,
                            height: 5
                        )
                    }
                    .padding(8)
                    .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .appCard()
    }

    private func shiftMonth(by delta: Int) {
        guard let next = calendar.date(byAdding: .month, value: delta, to: monthStart) else { return }
        withAnimation(.snappy) {
            displayedMonth = next
        }
    }
}
