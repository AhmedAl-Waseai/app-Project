import WidgetKit
import SwiftUI

// هذا الملف يخص هدف الـ Widget فقط (لا تضعه في هدف التطبيق).
// يحتاج أيضاً Core/Shared/WidgetSnapshot.swift في هدف الـ Widget.

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let snapshot = context.isPreview ? WidgetSnapshot.sample : (WidgetSnapshot.load() ?? .empty)
        completion(TodayEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let entry = TodayEntry(date: .now, snapshot: WidgetSnapshot.load() ?? .empty)
        let next = Date().addingTimeInterval(30 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

private func tint(_ name: String) -> Color {
    switch name {
    case "blue": .blue
    case "green": .green
    case "orange": .orange
    case "red": .red
    case "purple": .purple
    case "pink": .pink
    case "teal": .teal
    case "indigo": .indigo
    default: .indigo
    }
}

private struct RingView: View {
    let fraction: Double
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    private var snapshot: WidgetSnapshot { entry.snapshot }

    var body: some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar"))
            .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        if !snapshot.isFromToday {
            staleView
        } else {
            switch family {
            case .systemMedium:
                mediumView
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
    }

    private var staleView: some View {
        VStack(spacing: 6) {
            Image(systemName: "arrow.clockwise")
                .font(.title3)
            Text("افتح Personal OS لتحديث يومك")
                .font(.caption)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
    }

    private var smallView: some View {
        VStack(spacing: 8) {
            ZStack {
                RingView(fraction: snapshot.fraction)
                Text("\(Int((snapshot.fraction * 100).rounded()))%")
                    .font(.system(.headline, design: .rounded, weight: .bold))
            }
            .frame(width: 74, height: 74)

            Text("\(snapshot.done) من \(snapshot.total) اليوم")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(spacing: 6) {
                ZStack {
                    RingView(fraction: snapshot.fraction)
                    Text("\(Int((snapshot.fraction * 100).rounded()))%")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                }
                .frame(width: 66, height: 66)

                Text("\(snapshot.done)/\(snapshot.total)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                if snapshot.habits.isEmpty {
                    Text("لا عادات مجدولة اليوم")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.habits.prefix(4)) { habit in
                        HStack(spacing: 6) {
                            Image(systemName: habit.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(habit.isDone ? tint(habit.colorName) : Color.secondary)
                            Text(habit.name)
                                .font(.footnote)
                                .lineLimit(1)
                                .strikethrough(habit.isDone)
                                .foregroundStyle(habit.isDone ? Color.secondary : Color.primary)
                            Spacer(minLength: 0)
                        }
                        .widgetURL(URL(string: "personalos://habit/\(habit.id.uuidString)"))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    #if os(iOS)
    private var circularView: some View {
        Gauge(value: snapshot.fraction) {
            Text("اليوم")
        } currentValueLabel: {
            Text("\(snapshot.done)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("اليوم \(snapshot.done)/\(snapshot.total)")
                .font(.headline)
            ProgressView(value: snapshot.fraction)
        }
    }
    #endif
}

struct TodayWidget: Widget {
    let kind = "PersonalOSToday"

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
        .configurationDisplayName("تقدّم اليوم")
        .description("نسبة إنجاز عاداتك ومهامك اليوم.")
        .supportedFamilies(families)
    }
}

@main
struct PersonalOSWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}
