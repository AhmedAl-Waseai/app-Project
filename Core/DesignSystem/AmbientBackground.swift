import SwiftUI

/// الخلفية المحيطية الموحّدة لكل ثيم (Classic / Frost / Aurora)،
/// متكيفة مع الوضعين الفاتح والداكن وتفضيلات Reduce Transparency وReduce Motion.
struct AmbientBackground: View {
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var drift = false

    private var tokens: ThemeTokens {
        ThemeTokens.resolve(
            for: theme.visualTheme,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            colorIdentity: theme.colorIdentity
        )
    }

    var body: some View {
        Group {
            switch theme.visualTheme {
            case .classic:
                classicCanvas
            case .frost:
                frostCanvas
            case .aurora:
                auroraCanvas
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - Classic

    private var classicCanvas: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [tokens.canvasTop, tokens.canvasMid, tokens.canvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                RadialGradient(
                    colors: [tokens.ambientPrimary, tokens.ambientSecondary, .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 380
                )
            }
        }
    }

    // MARK: - Frost (REF-1: Cool grey-blue canvas + soft radial light)

    private var frostCanvas: some View {
        ZStack {
            LinearGradient(
                colors: [tokens.canvasTop, tokens.canvasMid, tokens.canvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                RadialGradient(
                    colors: [tokens.ambientPrimary, tokens.ambientSecondary, .clear],
                    center: UnitPoint(x: 0.25, y: 0.14),
                    startRadius: 16,
                    endRadius: 520
                )
            }
        }
    }

    // MARK: - Aurora (REF-2: Vivid steel-blue + flowing blurred ribbons)

    private var auroraCanvas: some View {
        ZStack {
            LinearGradient(
                colors: [tokens.canvasTop, tokens.canvasMid, tokens.canvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let shiftX: CGFloat = (!reduceMotion && drift) ? w * 0.04 : 0
                    let shiftY: CGFloat = (!reduceMotion && drift) ? h * 0.03 : 0

                    ZStack {
                        // Indigo ribbon
                        Capsule()
                            .fill(tokens.ambientPrimary)
                            .frame(width: w * 1.15, height: h * 0.34)
                            .rotationEffect(.degrees(-22))
                            .offset(x: -w * 0.12 + shiftX, y: -h * 0.18 - shiftY)
                            .blur(radius: 64)

                        // Pink ribbon
                        Capsule()
                            .fill(tokens.ambientSecondary)
                            .frame(width: w * 1.05, height: h * 0.28)
                            .rotationEffect(.degrees(18))
                            .offset(x: w * 0.16 - shiftX, y: h * 0.14 + shiftY)
                            .blur(radius: 72)

                        // Soft white mist ribbon
                        Ellipse()
                            .fill(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.45))
                            .frame(width: w * 0.85, height: h * 0.26)
                            .rotationEffect(.degrees(-12))
                            .offset(x: -w * 0.06, y: h * 0.02 + shiftY)
                            .blur(radius: 68)
                    }
                    .frame(width: w, height: h)
                    .drawingGroup()
                }
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 24).repeatForever(autoreverses: true)) {
                        drift = true
                    }
                }
            }
        }
    }
}
