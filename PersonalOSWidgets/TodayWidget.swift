import SwiftUI
import WidgetKit

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        let snapshot = WidgetTimelineBuilder.previewSnapshot(context: context)
        completion(SnapshotEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snapshot = WidgetSnapshotV2.load() ?? .empty
        completion(WidgetTimelineBuilder.buildTimeline(snapshot: snapshot))
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var snapshot: WidgetSnapshotV2 { entry.snapshot }
    private var today: WidgetTodaySection { snapshot.today }
    private var isEnglish: Bool { snapshot.isEnglish }
    private var homeURL: URL { WidgetDeepLinkBuilder.url(for: .home) }

    var body: some View {
        WidgetShell(snapshot: snapshot) {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        if !snapshot.isFromSameDay(as: entry.date) {
            WidgetStaleView(isEnglish: isEnglish)
        } else {
            switch family {
            case .systemMedium:
                mediumView
                    .widgetURL(homeURL)
            #if os(iOS)
            case .accessoryCircular:
                circularView
                    .widgetURL(homeURL)
            case .accessoryRectangular:
                rectangularView
                    .widgetURL(homeURL)
            #endif
            default:
                smallView
                    .widgetURL(homeURL)
            }
        }
    }

    private var smallView: some View {
        VStack(spacing: 8) {
            if today.total == 0 && today.habits.isEmpty {
                WidgetEmptyView(
                    systemImage: "checklist",
                    message: WidgetCopy.noHabitsToday(isEnglish: isEnglish),
                    tint: WidgetColorPalette.accentIndigo
                )
            } else {
                ZStack {
                    WidgetRingView(
                        fraction: today.fraction,
                        lineWidth: 8,
                        tint: WidgetColorPalette.accentIndigo
                    )
                    Text(WidgetCopy.percentText(today.fraction, isEnglish: isEnglish))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                .frame(width: 72, height: 72)

                Text(WidgetCopy.todayCountSummary(done: today.done, total: today.total, isEnglish: isEnglish))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(spacing: 6) {
                ZStack {
                    WidgetRingView(
                        fraction: today.fraction,
                        lineWidth: 8,
                        tint: WidgetColorPalette.accentIndigo
                    )
                    Text(WidgetCopy.percentText(today.fraction, isEnglish: isEnglish))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                .frame(width: 66, height: 66)

                Text("\(today.done)/\(today.total)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                if today.habits.isEmpty {
                    WidgetEmptyView(
                        systemImage: "sparkles",
                        message: WidgetCopy.noHabitsToday(isEnglish: isEnglish),
                        tint: WidgetColorPalette.accentIndigo
                    )
                } else {
                    ForEach(today.habits.prefix(4)) { habit in
                        Link(destination: WidgetDeepLinkBuilder.url(for: .habit(habit.id))) {
                            habitRow(habit)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func habitRow(_ habit: WidgetHabitItem) -> some View {
        let hideTitle = snapshot.hideTitlesInWidget || habit.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        HStack(spacing: 6) {
            Image(systemName: habit.isDone ? "checkmark.circle.fill" : "circle")
                .font(.caption)
                .foregroundStyle(habit.isDone ? WidgetColorPalette.color(from: habit.colorName) : Color.secondary)

            if hideTitle {
                Text(WidgetCopy.genericHabit(isEnglish: isEnglish))
                    .font(.footnote)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(habit.isDone ? Color.secondary : Color.primary)
            } else {
                Text(habit.name)
                    .font(.footnote)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .strikethrough(habit.isDone)
                    .foregroundStyle(habit.isDone ? Color.secondary : Color.primary)
                    .privacySensitive()
            }
            Spacer(minLength: 0)
        }
    }

    #if os(iOS)
    private var circularView: some View {
        Gauge(value: today.fraction) {
            Text(WidgetCopy.todayTitle(isEnglish: isEnglish))
        } currentValueLabel: {
            Text("\(today.done)")
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(WidgetCopy.todayTitle(isEnglish: isEnglish))
                    .font(.headline)
                Spacer(minLength: 0)
                Text("\(today.done)/\(today.total)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
            }
            ProgressView(value: today.fraction)
            Text(WidgetCopy.percentText(today.fraction, isEnglish: isEnglish))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
    #endif
}

struct TodayWidget: Widget {
    let kind = WidgetKinds.today

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringResource("تقدّم اليوم"))
        .description(LocalizedStringResource("نسبة إنجاز عاداتك ومهامك اليوم."))
        .supportedFamilies(families)
    }
}

#Preview("Today Small", as: .systemSmall) {
    TodayWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#Preview("Today Medium", as: .systemMedium) {
    TodayWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#if os(iOS)
#Preview("Today Circular", as: .accessoryCircular) {
    TodayWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#Preview("Today Rectangular", as: .accessoryRectangular) {
    TodayWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}
#endif
