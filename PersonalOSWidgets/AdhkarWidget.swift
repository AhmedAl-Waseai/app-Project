import SwiftUI
import WidgetKit

struct AdhkarProvider: TimelineProvider {
    private static let defaultMorningMinutes = 6 * 60
    private static let defaultEveningMinutes = 17 * 60 + 30

    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        let snapshot = WidgetTimelineBuilder.previewSnapshot(context: context)
        completion(SnapshotEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snapshot = WidgetSnapshotV2.load() ?? .empty
        let morningTime = snapshot.adhkar.morning.reminderMinutes ?? Self.defaultMorningMinutes
        let eveningTime = snapshot.adhkar.evening.reminderMinutes ?? Self.defaultEveningMinutes
        let timeline = WidgetTimelineBuilder.buildTimeline(
            snapshot: snapshot,
            adhkarTimes: [morningTime, eveningTime]
        )
        completion(timeline)
    }
}

struct AdhkarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var snapshot: WidgetSnapshotV2 { entry.snapshot }
    private var adhkar: WidgetAdhkarSection { snapshot.adhkar }
    private var isEnglish: Bool { snapshot.isEnglish }

    private var morningMinutes: Int { adhkar.morning.reminderMinutes ?? (6 * 60) }
    private var eveningMinutes: Int { adhkar.evening.reminderMinutes ?? (17 * 60 + 30) }

    private var resolution: AdhkarWidgetPeriodResolver.Resolution {
        AdhkarWidgetPeriodResolver.resolve(
            now: entry.date,
            morningTime: morningMinutes,
            eveningTime: eveningMinutes,
            morningStatus: adhkar.morning.status,
            eveningStatus: adhkar.evening.status
        )
    }

    private var linkPeriod: WidgetAdhkarPeriodLink {
        switch resolution {
        case .session(let period, _):
            return period
        case .allCompleted:
            let cal = Calendar.gregorian()
            let nowMinutes = cal.component(.hour, from: entry.date) * 60 + cal.component(.minute, from: entry.date)
            return nowMinutes >= eveningMinutes ? .evening : .morning
        }
    }

    private var destinationURL: URL {
        WidgetDeepLinkBuilder.url(for: .adhkar(linkPeriod))
    }

    private var isEmptyCatalog: Bool {
        adhkar.morning.totalItems == 0 && adhkar.evening.totalItems == 0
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
        } else if isEmptyCatalog {
            emptyView
                .widgetURL(WidgetDeepLinkBuilder.url(for: .adhkar(.morning)))
        } else {
            Group {
                switch family {
                #if os(iOS)
                case .accessoryCircular:
                    circularView
                case .accessoryRectangular:
                    rectangularView
                #endif
                default:
                    smallView
                }
            }
            .widgetURL(destinationURL)
        }
    }

    @ViewBuilder
    private var emptyView: some View {
        #if os(iOS)
        if family == .accessoryCircular {
            Gauge(value: 0) {
                Image(systemName: "sun.max")
            } currentValueLabel: {
                Text(WidgetCopy.percentText(0, isEnglish: isEnglish))
                    .monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            WidgetEmptyView(
                systemImage: "hands.sparkles.fill",
                message: WidgetCopy.noAdhkar(isEnglish: isEnglish),
                tint: WidgetColorPalette.amber
            )
        }
        #else
        WidgetEmptyView(
            systemImage: "hands.sparkles.fill",
            message: WidgetCopy.noAdhkar(isEnglish: isEnglish),
            tint: WidgetColorPalette.amber
        )
        #endif
    }

    private var displayFraction: Double {
        switch resolution {
        case .session(let period, _):
            return period == .morning ? adhkar.morning.fraction : adhkar.evening.fraction
        case .allCompleted:
            return 1.0
        }
    }

    private var displayStatus: WidgetAdhkarStatus {
        switch resolution {
        case .session(let period, _):
            return period == .morning ? adhkar.morning.status : adhkar.evening.status
        case .allCompleted:
            return .completed
        }
    }

    private var displayTint: Color {
        switch resolution {
        case .session(.morning, _): return WidgetColorPalette.amber
        case .session(.evening, _): return WidgetColorPalette.accentIndigo
        case .allCompleted: return WidgetColorPalette.emerald
        }
    }

    private var displayIcon: String {
        switch resolution {
        case .session(.morning, _): return "sunrise.fill"
        case .session(.evening, _): return "moon.stars.fill"
        case .allCompleted: return "checkmark.seal.fill"
        }
    }

    private var sessionTitle: String {
        switch resolution {
        case .session(let period, _):
            return WidgetCopy.adhkarSessionTitle(period, isEnglish: isEnglish)
        case .allCompleted:
            return WidgetCopy.adhkarAllCompletedTitle(isEnglish: isEnglish)
        }
    }

    private var shortLabel: String {
        switch resolution {
        case .session(let period, _):
            return WidgetCopy.adhkarShortTitle(period, isEnglish: isEnglish)
        case .allCompleted:
            return WidgetCopy.adhkarAllCompletedShort(isEnglish: isEnglish)
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: displayIcon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(displayTint)
                Spacer(minLength: 0)
                Text(WidgetCopy.adhkarStatusLabel(displayStatus, isEnglish: isEnglish))
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(displayTint.opacity(0.18), in: Capsule())
                    .foregroundStyle(displayTint)
            }

            HStack {
                Spacer(minLength: 0)
                ZStack {
                    WidgetRingView(fraction: displayFraction, lineWidth: 7, tint: displayTint)
                    Text(WidgetCopy.percentText(displayFraction, isEnglish: isEnglish))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                .frame(width: 58, height: 58)
                Spacer(minLength: 0)
            }

            Text(sessionTitle)
                .font(.caption.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    #if os(iOS)
    // شاشة القفل: حالة الجلسة ونسبة الإنجاز فقط، دون نصوص أذكار أو عدادات تفصيلية.
    private var circularView: some View {
        Gauge(value: displayFraction) {
            Image(systemName: displayIcon)
        } currentValueLabel: {
            Text(WidgetCopy.percentText(displayFraction, isEnglish: isEnglish))
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: displayIcon)
                    .font(.caption)
                Text(shortLabel)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(WidgetCopy.percentText(displayFraction, isEnglish: isEnglish))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
            }
            ProgressView(value: displayFraction)
            Text(WidgetCopy.adhkarStatusLabel(displayStatus, isEnglish: isEnglish))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
    #endif
}

struct AdhkarWidget: Widget {
    let kind = WidgetKinds.adhkar

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .accessoryCircular, .accessoryRectangular]
        #else
        [.systemSmall]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AdhkarProvider()) { entry in
            AdhkarWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringResource("الأذكار"))
        .description(LocalizedStringResource("حالة جلسة الأذكار المناسبة للوقت ونسبة إنجازها."))
        .supportedFamilies(families)
    }
}

#Preview("Adhkar Small", as: .systemSmall) {
    AdhkarWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.allAdhkarCompleted())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#if os(iOS)
#Preview("Adhkar Circular", as: .accessoryCircular) {
    AdhkarWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.allAdhkarCompleted())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#Preview("Adhkar Rectangular", as: .accessoryRectangular) {
    AdhkarWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.allAdhkarCompleted())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}
#endif
