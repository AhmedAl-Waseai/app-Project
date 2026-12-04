import SwiftUI

/// سطح هادئ بحد رفيع ولمسة لونية خفيفة دون توهجات مشتّتة.
struct AtmosphericGlowCard<Content: View>: View {
    var glowColor: Color = AppColors.emberCoral
    var glowAlignment: Alignment = .topTrailing
    var padding: CGFloat = AppSpacing.md
    @ViewBuilder var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(0.09)
                            : Color.black.opacity(0.07),
                        lineWidth: 1
                    )
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.14 : 0.03),
                radius: AppElevation.cardRadius,
                x: 0,
                y: AppElevation.cardY
            )
    }

    private var background: some View {
        ZStack(alignment: glowAlignment) {
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .fill(AppColors.cardBackground)

            RadialGradient(
                colors: [
                    glowColor.opacity(colorScheme == .dark ? 0.10 : 0.05),
                    glowColor.opacity(0)
                ],
                center: glowUnitPoint,
                startRadius: 4,
                endRadius: 200
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .allowsHitTesting(false)
        }
    }

    private var glowUnitPoint: UnitPoint {
        switch glowAlignment {
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomTrailing: .bottomTrailing
        default: .center
        }
    }
}

/// شارة عدّ تنازلي أو حالة موعد واضحة ومضغوطة.
struct DeadlinePill: View {
    enum Tone {
        case normal
        case approaching
        case overdue
        case completed

        var tint: Color {
            switch self {
            case .normal: AppColors.signalTeal
            case .approaching: AppColors.luminousAmber
            case .overdue: AppColors.crimson
            case .completed: AppColors.emerald
            }
        }
    }

    let text: String
    var systemImage: String? = "clock"
    var tone: Tone = .normal

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(tone.tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(tone.tint.opacity(0.11), in: Capsule(style: .continuous))
    }
}

/// حلقة عدّ تنازلي وتقدّم دقيقة.
struct CountdownRing: View {
    let progress: Double
    var tint: Color = AppColors.emberCoral
    var lineWidth: CGFloat = 7
    var centerValue: String? = nil
    var centerSubtitle: String? = nil
    var systemImage: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(colorScheme == .dark ? 0.18 : 0.14), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.82), value: clamped)

            VStack(spacing: 0) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
                if let centerValue {
                    Text(centerValue)
                        .font(.system(.callout, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .contentTransition(.numericText())
                }
                if let centerSubtitle {
                    Text(centerSubtitle)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .padding(lineWidth / 2)
    }
}

/// عقدة محور الخط الزمني العمودي.
struct TimelineSpineNode: View {
    enum State {
        case completed
        case active
        case overdue
        case upcoming

        var tint: Color {
            switch self {
            case .completed: AppColors.emerald
            case .active: AppColors.brightTeal
            case .overdue: AppColors.crimson
            case .upcoming: AppColors.electricIndigo
            }
        }
    }

    let state: State
    var isLast: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(state.tint.opacity(0.16))
                    .frame(width: 18, height: 18)

                Circle()
                    .fill(state.tint)
                    .frame(width: 8, height: 8)
            }

            if !isLast {
                Rectangle()
                    .fill(state.tint.opacity(0.28))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(width: 18)
    }
}
