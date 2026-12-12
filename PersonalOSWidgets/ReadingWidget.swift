import SwiftUI
import WidgetKit

struct ReadingProvider: TimelineProvider {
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

struct ReadingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var snapshot: WidgetSnapshotV2 { entry.snapshot }
    private var reading: WidgetReadingSection { snapshot.reading }
    private var isEnglish: Bool { snapshot.isEnglish }

    private var destinationURL: URL {
        if let book = reading.currentBook {
            return WidgetDeepLinkBuilder.url(for: .book(book.id))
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
        } else if let book = reading.currentBook {
            Group {
                switch family {
                case .systemMedium:
                    mediumView(book)
                #if os(iOS)
                case .accessoryRectangular:
                    rectangularView(book)
                #endif
                default:
                    smallView(book)
                }
            }
            .widgetURL(destinationURL)
        } else {
            WidgetEmptyView(
                systemImage: "book.closed",
                message: WidgetCopy.noBook(isEnglish: isEnglish),
                tint: WidgetColorPalette.accentIndigo
            )
            .widgetURL(WidgetDeepLinkBuilder.url(for: .home))
        }
    }

    private func primaryFraction(for book: WidgetReadingBookSummary) -> Double {
        if let total = book.totalPages, total > 0 {
            return book.bookFraction
        }
        return book.dailyFraction
    }

    private func smallView(_ book: WidgetReadingBookSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "book.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetColorPalette.accentIndigo)
                Text(WidgetCopy.readingHeader(isEnglish: isEnglish))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            bookTitleText(book)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(WidgetCopy.pageProgress(current: book.currentPage, total: book.totalPages, isEnglish: isEnglish))
                        .font(.caption.monospacedDigit().weight(.medium))
                    Spacer(minLength: 0)
                    Text(WidgetCopy.percentText(primaryFraction(for: book), isEnglish: isEnglish))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: primaryFraction(for: book))
                    .tint(WidgetColorPalette.accentIndigo)

                Text(WidgetCopy.dailyReadingProgress(pagesToday: book.pagesToday, dailyGoal: book.dailyPageGoal, isEnglish: isEnglish))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func mediumView(_ book: WidgetReadingBookSummary) -> some View {
        let ringFraction = primaryFraction(for: book)
        return HStack(spacing: 16) {
            ZStack {
                WidgetRingView(
                    fraction: ringFraction,
                    lineWidth: 9,
                    tint: WidgetColorPalette.accentIndigo
                )
                Text(WidgetCopy.percentText(ringFraction, isEnglish: isEnglish))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
            }
            .frame(width: 76, height: 76)

            VStack(alignment: .leading, spacing: 6) {
                Label(WidgetCopy.readingHeader(isEnglish: isEnglish), systemImage: "book.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetColorPalette.accentIndigo)

                bookTitleText(book)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                Text(WidgetCopy.pageProgress(current: book.currentPage, total: book.totalPages, isEnglish: isEnglish))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if let goal = book.dailyPageGoal, goal > 0 {
                    VStack(alignment: .leading, spacing: 3) {
                        ProgressView(value: book.dailyFraction)
                            .tint(WidgetColorPalette.emerald)
                        Text(WidgetCopy.dailyReadingProgress(pagesToday: book.pagesToday, dailyGoal: goal, isEnglish: isEnglish))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(WidgetCopy.dailyReadingProgress(pagesToday: book.pagesToday, dailyGoal: nil, isEnglish: isEnglish))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func bookTitleText(_ book: WidgetReadingBookSummary) -> some View {
        let hideTitle = snapshot.hideTitlesInWidget || book.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hideTitle {
            Text(WidgetCopy.genericBook(isEnglish: isEnglish))
        } else {
            Text(book.title)
                .privacySensitive()
        }
    }

    #if os(iOS)
    private func rectangularView(_ book: WidgetReadingBookSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(WidgetCopy.readingHeader(isEnglish: isEnglish))
                    .font(.headline)
                Spacer(minLength: 0)
                Text(WidgetCopy.pageProgress(current: book.currentPage, total: book.totalPages, isEnglish: isEnglish))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
            }
            ProgressView(value: primaryFraction(for: book))
            Text(WidgetCopy.dailyReadingProgress(pagesToday: book.pagesToday, dailyGoal: book.dailyPageGoal, isEnglish: isEnglish))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
    #endif
}

struct ReadingWidget: Widget {
    let kind = WidgetKinds.reading

    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ReadingProvider()) { entry in
            ReadingWidgetView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringResource("تقدّم القراءة"))
        .description(LocalizedStringResource("كتابك الحالي وصفحتك وتقدّم هدف اليوم."))
        .supportedFamilies(families)
    }
}

#Preview("Reading Small", as: .systemSmall) {
    ReadingWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#Preview("Reading Medium", as: .systemMedium) {
    ReadingWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}

#if os(iOS)
#Preview("Reading Rectangular", as: .accessoryRectangular) {
    ReadingWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.normal())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.empty())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.stale())
    SnapshotEntry(date: .now, snapshot: WidgetPreviewFixtures.hiddenTitles())
}
#endif
