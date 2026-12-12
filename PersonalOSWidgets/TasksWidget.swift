import SwiftUI
import WidgetKit

struct TasksProvider: TimelineProvider {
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

struct TasksWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var snapshot: WidgetSnapshotV2 { entry.snapshot }
    private var tasks: WidgetTasksSection { snapshot.tasks }
    private var isEnglish: Bool { snapshot.isEnglish }

    private var primaryURL: URL {
        if let first = tasks.topTasks.first {
            return WidgetDeepLinkBuilder.url(for: .task(first.id))
        }
        return WidgetDeepLinkBuilder.url(for: .home)
    }

    private var homeURL: URL {
        WidgetDeepLinkBuilder.url(for: .home)
    }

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
            case .accessoryRectangular:
                rectangularView
                    .widgetURL(primaryURL)
            #endif
            default:
                smallView
                    .widgetURL(primaryURL)
            }
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(WidgetCopy.tasksHeader(isEnglish: isEnglish))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if tasks.overdueCount > 0 {
                    overdueBadge(tasks.overdueCount)
                }
            }

            if tasks.topTasks.isEmpty {
                WidgetEmptyView(
                    systemImage: "checkmark.circle",
                    message: WidgetCopy.noTasksToday(isEnglish: isEnglish),
                    tint: WidgetColorPalette.emerald
                )
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(tasks.topTasks.prefix(2)) { task in
                        taskRow(task, showTime: false)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label(WidgetCopy.tasksHeader(isEnglish: isEnglish), systemImage: "checklist")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(WidgetColorPalette.teal)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if tasks.overdueCount > 0 {
                    overdueBadge(tasks.overdueCount)
                }

                Text("\(tasks.doneTodayCount)/\(tasks.totalTodayCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if tasks.topTasks.isEmpty {
                WidgetEmptyView(
                    systemImage: "checkmark.circle",
                    message: WidgetCopy.noTasksToday(isEnglish: isEnglish),
                    tint: WidgetColorPalette.emerald
                )
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(tasks.topTasks.prefix(4)) { task in
                        Link(destination: WidgetDeepLinkBuilder.url(for: .task(task.id))) {
                            taskRow(task, showTime: true)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func overdueBadge(_ count: Int) -> some View {
        Text(WidgetCopy.overdueBadge(count, isEnglish: isEnglish))
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(WidgetColorPalette.coral.opacity(0.2), in: Capsule())
            .foregroundStyle(WidgetColorPalette.coral)
    }

    @ViewBuilder
    private func taskRow(_ task: WidgetTaskItem, showTime: Bool) -> some View {
        let hideTitle = snapshot.hideTitlesInWidget || task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        HStack(spacing: 6) {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .font(.caption)
                .foregroundStyle(task.isDone ? WidgetColorPalette.emerald : WidgetColorPalette.teal)

            if hideTitle {
                Text(WidgetCopy.genericTask(isEnglish: isEnglish))
                    .font(.footnote)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
            } else {
                Text(task.title)
                    .font(.footnote)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                    .privacySensitive()
            }

            Spacer(minLength: 0)

            if showTime, let minutes = task.timeMinutes {
                Text(WidgetCopy.formatMinutes(minutes, isEnglish: isEnglish))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    #if os(iOS)
    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(WidgetCopy.tasksHeader(isEnglish: isEnglish))
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(tasks.doneTodayCount)/\(tasks.totalTodayCount)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
            }
            ProgressView(value: tasks.fraction)
            if tasks.overdueCount > 0 {
                Text(WidgetCopy.overdueBadge(tasks.overdueCount, isEnglish: isEnglish))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Text(WidgetCopy.percentText(tasks.fraction, isEnglish: isEnglish))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
    #endif
}

struct TasksWidget: Widget {
    let kind = WidgetKinds.tasks

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TasksProvider()) { entry in
            TasksWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringResource("مهام اليوم"))
        .description(LocalizedStringResource("أهم مهام اليوم وعداد المهام المتأخرة."))
        .supportedFamilies(families)
    }
}

#Preview("Tasks Small", as: .systemSmall) {
    TasksWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#Preview("Tasks Medium", as: .systemMedium) {
    TasksWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#if os(iOS)
#Preview("Tasks Rectangular", as: .accessoryRectangular) {
    TasksWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}
#endif
