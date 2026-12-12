import SwiftUI
import WidgetKit

// MARK: - Localized Copy

nonisolated enum WidgetCopy {
    static func arLatnLocale() -> Locale {
        var components = Locale.Components(identifier: "ar_SA")
        components.numberingSystem = "latn"
        return Locale(components: components)
    }

    static func staleTitle(isEnglish: Bool) -> String {
        isEnglish ? "Open Personal OS to refresh your day" : "افتح Personal OS لتحديث يومك"
    }

    static func staleCompact(isEnglish: Bool) -> String {
        isEnglish ? "Open app to refresh" : "افتح التطبيق للتحديث"
    }

    static func todayTitle(isEnglish: Bool) -> String {
        isEnglish ? "Today" : "اليوم"
    }

    static func todayCountSummary(done: Int, total: Int, isEnglish: Bool) -> String {
        isEnglish ? "\(done) of \(total) today" : "\(done) من \(total) اليوم"
    }

    static func noHabitsToday(isEnglish: Bool) -> String {
        isEnglish ? "No habits scheduled today" : "لا عادات مجدولة اليوم"
    }

    static func genericHabit(isEnglish: Bool) -> String {
        isEnglish ? "Habit" : "عادة"
    }

    static func tasksHeader(isEnglish: Bool) -> String {
        isEnglish ? "Today's Tasks" : "مهام اليوم"
    }

    static func noTasksToday(isEnglish: Bool) -> String {
        isEnglish ? "No tasks for today" : "لا مهام لليوم"
    }

    static func genericTask(isEnglish: Bool) -> String {
        isEnglish ? "Task" : "مهمة"
    }

    static func overdueBadge(_ count: Int, isEnglish: Bool) -> String {
        isEnglish ? "\(count) overdue" : "متأخرة \(count)"
    }

    static func goalHeader(isEnglish: Bool) -> String {
        isEnglish ? "Goal" : "الهدف"
    }

    static func noActiveGoal(isEnglish: Bool) -> String {
        isEnglish ? "No active goal" : "لا هدف نشط حالياً"
    }

    static func genericGoal(isEnglish: Bool) -> String {
        isEnglish ? "Goal" : "هدف"
    }

    static func activeGoalsCount(_ count: Int, isEnglish: Bool) -> String {
        isEnglish ? "\(count) active" : "\(count) نشطة"
    }

    static func daysRemainingLabel(_ days: Int, isEnglish: Bool) -> String {
        if days == 0 {
            return isEnglish ? "Due today" : "موعده اليوم"
        } else if days > 0 {
            return isEnglish ? "\(days)d left" : "متبقي \(days) ي"
        } else {
            let overdue = abs(days)
            return isEnglish ? "\(overdue)d overdue" : "متأخر \(overdue) ي"
        }
    }

    static func adhkarSessionTitle(_ period: WidgetAdhkarPeriodLink, isEnglish: Bool) -> String {
        switch period {
        case .morning: return isEnglish ? "Morning Adhkar" : "أذكار الصباح"
        case .evening: return isEnglish ? "Evening Adhkar" : "أذكار المساء"
        }
    }

    static func adhkarShortTitle(_ period: WidgetAdhkarPeriodLink, isEnglish: Bool) -> String {
        switch period {
        case .morning: return isEnglish ? "Morning" : "الصباح"
        case .evening: return isEnglish ? "Evening" : "المساء"
        }
    }

    static func adhkarStatusLabel(_ status: WidgetAdhkarStatus, isEnglish: Bool) -> String {
        switch status {
        case .notStarted: return isEnglish ? "Not started" : "لم تبدأ"
        case .inProgress: return isEnglish ? "In progress" : "جارية"
        case .completed:  return isEnglish ? "Completed" : "مكتملة"
        }
    }

    static func adhkarAllCompletedTitle(isEnglish: Bool) -> String {
        isEnglish ? "Today's adhkar complete" : "أتممت أذكار اليوم"
    }

    static func adhkarAllCompletedShort(isEnglish: Bool) -> String {
        isEnglish ? "Adhkar done" : "أذكار اليوم"
    }

    static func noAdhkar(isEnglish: Bool) -> String {
        isEnglish ? "No adhkar scheduled" : "لا أذكار مجدولة"
    }

    static func readingHeader(isEnglish: Bool) -> String {
        isEnglish ? "Reading" : "القراءة"
    }

    static func noBook(isEnglish: Bool) -> String {
        isEnglish ? "No book in progress" : "لا كتاب قيد القراءة"
    }

    static func genericBook(isEnglish: Bool) -> String {
        isEnglish ? "Book" : "كتاب"
    }

    static func pageProgress(current: Int, total: Int?, isEnglish: Bool) -> String {
        if let total, total > 0 {
            return isEnglish ? "p. \(current)/\(total)" : "ص \(current)/\(total)"
        }
        return isEnglish ? "p. \(current)" : "ص \(current)"
    }

    static func dailyReadingProgress(pagesToday: Int, dailyGoal: Int?, isEnglish: Bool) -> String {
        if let dailyGoal, dailyGoal > 0 {
            return isEnglish ? "Today \(pagesToday)/\(dailyGoal) p." : "اليوم \(pagesToday)/\(dailyGoal) ص"
        }
        return isEnglish ? "Today \(pagesToday) p." : "اليوم \(pagesToday) ص"
    }

    static func formatMinutes(_ minutes: Int, isEnglish: Bool) -> String {
        let clamped = max(0, minutes) % (24 * 60)
        let h24 = clamped / 60
        let m = clamped % 60
        let h12 = h24 % 12 == 0 ? 12 : h24 % 12
        let period: String
        if isEnglish {
            period = h24 < 12 ? "AM" : "PM"
        } else {
            period = h24 < 12 ? "ص" : "م"
        }
        return String(format: "%d:%02d %@", h12, m, period)
    }

    static func percentText(_ fraction: Double, isEnglish: Bool) -> String {
        let clamped = min(max(fraction, 0), 1)
        let locale = isEnglish ? Locale(identifier: "en_US") : arLatnLocale()
        return clamped.formatted(
            .percent
                .precision(.fractionLength(0))
                .locale(locale)
        )
    }
}

// MARK: - Colors & Rings

enum WidgetColorPalette {
    static let accentIndigo = Color(red: 0.42, green: 0.47, blue: 0.98)
    static let teal = Color(red: 0.18, green: 0.78, blue: 0.74)
    static let emerald = Color(red: 0.22, green: 0.80, blue: 0.56)
    static let amber = Color(red: 0.96, green: 0.72, blue: 0.24)
    static let coral = Color(red: 0.95, green: 0.42, blue: 0.38)

    static func color(from name: String) -> Color {
        switch name.lowercased() {
        case "blue": return .blue
        case "green", "emerald": return emerald
        case "red", "crimson": return coral
        case "orange", "amber": return amber
        case "purple", "indigo": return accentIndigo
        case "pink": return .pink
        case "teal": return teal
        case "mint": return .mint
        case "yellow": return .yellow
        default: return accentIndigo
        }
    }
}

struct WidgetRingView: View {
    let fraction: Double
    var lineWidth: CGFloat = 8
    var tint: Color = WidgetColorPalette.accentIndigo

    private var clamped: Double { min(max(fraction, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: - Timeline Entry & Shared Shell

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshotV2
}

enum WidgetTimelineBuilder {
    static func previewSnapshot(context: TimelineProviderContext) -> WidgetSnapshotV2 {
        context.isPreview ? .sample : (WidgetSnapshotV2.load() ?? .empty)
    }

    static func buildTimeline(
        now: Date = .now,
        snapshot: WidgetSnapshotV2,
        adhkarTimes: [Int] = []
    ) -> Timeline<SnapshotEntry> {
        let boundaries = WidgetTimelineDates.boundaries(now: now, adhkarTimes: adhkarTimes)
        let entryDates = [now] + boundaries
        let entries = entryDates.map { SnapshotEntry(date: $0, snapshot: snapshot) }
        let nextReload = boundaries.first ?? now.addingTimeInterval(60 * 60)
        return Timeline(entries: entries, policy: .after(nextReload))
    }
}

struct WidgetShell<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshotV2
    @ViewBuilder let content: () -> Content

    private var isAccessory: Bool {
        #if os(iOS)
        return family == .accessoryCircular || family == .accessoryRectangular || family == .accessoryInline
        #else
        return false
        #endif
    }

    var body: some View {
        content()
            .environment(\.layoutDirection, snapshot.isEnglish ? .leftToRight : .rightToLeft)
            .environment(\.locale, snapshot.isEnglish ? Locale(identifier: "en_US") : WidgetCopy.arLatnLocale())
            .environment(\.colorScheme, .dark)
            .containerBackground(for: .widget) {
                if isAccessory {
                    Color.clear
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.08, green: 0.09, blue: 0.14),
                            Color(red: 0.05, green: 0.06, blue: 0.09)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
    }
}

// MARK: - Shared Stale & Empty Views

struct WidgetStaleView: View {
    @Environment(\.widgetFamily) private var family
    let isEnglish: Bool

    var body: some View {
        Group {
            #if os(iOS)
            switch family {
            case .accessoryCircular:
                VStack(spacing: 2) {
                    Image(systemName: "arrow.clockwise")
                        .font(.headline)
                }
            case .accessoryRectangular:
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                    Text(WidgetCopy.staleCompact(isEnglish: isEnglish))
                        .font(.caption2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            default:
                systemBody
            }
            #else
            systemBody
            #endif
        }
        .foregroundStyle(.secondary)
        .widgetURL(WidgetDeepLinkBuilder.url(for: .home))
    }

    private var systemBody: some View {
        VStack(spacing: 8) {
            Image(systemName: "arrow.clockwise.circle")
                .font(.title2)
                .foregroundStyle(WidgetColorPalette.teal)
            Text(WidgetCopy.staleTitle(isEnglish: isEnglish))
                .font(.caption.weight(.medium))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WidgetEmptyView: View {
    let systemImage: String
    let message: String
    var tint: Color = WidgetColorPalette.teal

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(tint.opacity(0.85))
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Preview Fixtures

enum WidgetPreviewFixtures {
    static var todayKey: String {
        DayKey.today(calendar: .gregorian()).rawValue
    }

    static var yesterdayKey: String {
        DayKey.today(calendar: .gregorian()).adding(days: -1).rawValue
    }

    static func normal(now: Date = .now, isEnglish: Bool = false) -> WidgetSnapshotV2 {
        var snap = WidgetSnapshotV2.sample
        snap.updatedAt = now
        snap.dayKey = todayKey
        snap.language = isEnglish ? "en" : "ar"
        snap.hideTitlesInWidget = false
        return snap
    }

    static func empty(now: Date = .now, isEnglish: Bool = false) -> WidgetSnapshotV2 {
        WidgetSnapshotV2(
            updatedAt: now,
            dayKey: todayKey,
            hideTitlesInWidget: false,
            language: isEnglish ? "en" : "ar",
            today: .empty,
            tasks: .empty,
            goals: .empty,
            adhkar: .empty,
            reading: .empty
        )
    }

    static func stale(now: Date = .now, isEnglish: Bool = false) -> WidgetSnapshotV2 {
        var snap = WidgetSnapshotV2.sample
        snap.updatedAt = now.addingTimeInterval(-86_400)
        snap.dayKey = yesterdayKey
        snap.language = isEnglish ? "en" : "ar"
        return snap
    }

    static func hiddenTitles(now: Date = .now, isEnglish: Bool = false) -> WidgetSnapshotV2 {
        var snap = normal(now: now, isEnglish: isEnglish)
        snap.hideTitlesInWidget = true
        snap.today.habits = snap.today.habits.map {
            WidgetHabitItem(id: $0.id, name: "", icon: $0.icon, colorName: $0.colorName, isDone: $0.isDone)
        }
        snap.tasks.topTasks = snap.tasks.topTasks.map {
            WidgetTaskItem(id: $0.id, title: "", timeMinutes: $0.timeMinutes, isDone: $0.isDone)
        }
        if var goal = snap.goals.nearestGoal {
            goal.title = ""
            snap.goals.nearestGoal = goal
        }
        if var book = snap.reading.currentBook {
            book.title = ""
            snap.reading.currentBook = book
        }
        return snap
    }

    static func allAdhkarCompleted(now: Date = .now, isEnglish: Bool = false) -> WidgetSnapshotV2 {
        var snap = normal(now: now, isEnglish: isEnglish)
        snap.adhkar.morning.status = .completed
        snap.adhkar.morning.doneItems = snap.adhkar.morning.totalItems
        snap.adhkar.evening.status = .completed
        snap.adhkar.evening.doneItems = snap.adhkar.evening.totalItems
        return snap
    }
}
