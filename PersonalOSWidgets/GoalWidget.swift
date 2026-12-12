import SwiftUI
import WidgetKit

struct GoalProvider: TimelineProvider {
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

struct GoalWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var snapshot: WidgetSnapshotV2 { entry.snapshot }
    private var goals: WidgetGoalsSection { snapshot.goals }
    private var isEnglish: Bool { snapshot.isEnglish }

    private var destinationURL: URL {
        if let goal = goals.nearestGoal {
            return WidgetDeepLinkBuilder.url(for: .goal(goal.id))
        }
        return WidgetDeepLinkBuilder.url(for: .home)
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
        } else if let goal = goals.nearestGoal {
            Group {
                switch family {
                case .systemMedium:
                    mediumView(goal)
                #if os(iOS)
                case .accessoryCircular:
                    circularView(goal)
                #endif
                default:
                    smallView(goal)
                }
            }
            .widgetURL(destinationURL)
        } else {
            emptyContent
                .widgetURL(WidgetDeepLinkBuilder.url(for: .home))
        }
    }

    @ViewBuilder
    private var emptyContent: some View {
        #if os(iOS)
        if family == .accessoryCircular {
            Gauge(value: 0) {
                Image(systemName: "target")
            } currentValueLabel: {
                Text(WidgetCopy.percentText(0, isEnglish: isEnglish))
                    .monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            WidgetEmptyView(
                systemImage: "target",
                message: WidgetCopy.noActiveGoal(isEnglish: isEnglish),
                tint: WidgetColorPalette.teal
            )
        }
        #else
        WidgetEmptyView(
            systemImage: "target",
            message: WidgetCopy.noActiveGoal(isEnglish: isEnglish),
            tint: WidgetColorPalette.teal
        )
        #endif
    }

    private func smallView(_ goal: WidgetGoalSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ZStack {
                    WidgetRingView(
                        fraction: goal.fraction,
                        lineWidth: 6,
                        tint: WidgetColorPalette.teal
                    )
                    Text(WidgetCopy.percentText(goal.fraction, isEnglish: isEnglish))
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                .frame(width: 48, height: 48)

                Spacer(minLength: 0)

                if let days = goal.daysRemaining {
                    daysPill(days)
                }
            }

            Spacer(minLength: 0)

            goalTitleText(goal)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func mediumView(_ goal: WidgetGoalSummary) -> some View {
        HStack(spacing: 16) {
            ZStack {
                WidgetRingView(
                    fraction: goal.fraction,
                    lineWidth: 9,
                    tint: WidgetColorPalette.teal
                )
                Text(WidgetCopy.percentText(goal.fraction, isEnglish: isEnglish))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
            }
            .frame(width: 78, height: 78)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Label(WidgetCopy.goalHeader(isEnglish: isEnglish), systemImage: "target")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WidgetColorPalette.teal)
                    Spacer(minLength: 0)
                    if goals.activeCount > 0 {
                        Text(WidgetCopy.activeGoalsCount(goals.activeCount, isEnglish: isEnglish))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                goalTitleText(goal)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                if let days = goal.daysRemaining {
                    daysPill(days)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func goalTitleText(_ goal: WidgetGoalSummary) -> some View {
        let hideTitle = snapshot.hideTitlesInWidget || goal.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hideTitle {
            Text(WidgetCopy.genericGoal(isEnglish: isEnglish))
        } else {
            Text(goal.title)
                .privacySensitive()
        }
    }

    private func daysPill(_ days: Int) -> some View {
        let tint: Color = days < 0 ? WidgetColorPalette.coral : (days <= 3 ? WidgetColorPalette.amber : WidgetColorPalette.teal)
        return Text(WidgetCopy.daysRemainingLabel(days, isEnglish: isEnglish))
            .font(.caption2.monospacedDigit().weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.18), in: Capsule())
            .foregroundStyle(tint)
    }

    #if os(iOS)
    private func circularView(_ goal: WidgetGoalSummary) -> some View {
        Gauge(value: goal.fraction) {
            Image(systemName: "target")
        } currentValueLabel: {
            Text(WidgetCopy.percentText(goal.fraction, isEnglish: isEnglish))
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }
    #endif
}

struct GoalWidget: Widget {
    let kind = WidgetKinds.goal

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryCircular]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GoalProvider()) { entry in
            GoalWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringResource("تقدّم الأهداف"))
        .description(LocalizedStringResource("أقرب هدف ونسبة تقدّمه والأيام المتبقية."))
        .supportedFamilies(families)
    }
}

#Preview("Goal Small", as: .systemSmall) {
    GoalWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#Preview("Goal Medium", as: .systemMedium) {
    GoalWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#if os(iOS)
#Preview("Goal Circular", as: .accessoryCircular) {
    GoalWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}
#endif
