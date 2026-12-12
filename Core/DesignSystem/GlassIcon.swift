import SwiftUI

/// أيقونة زجاجية متجهة (Vector) مزدوجة الطبقات:
/// - طبقة خلفية متوهجة بتدرج لوني مائل قليلاً لإبراز العمق.
/// - طبقة أمامية صقيعية شبه شفافة بلمعة بيضاء 1px على الحواف العلوية-الأمامية وتوهج داخلي ناعم.
/// - رمز SF Symbol أمامي بوزن موحّد وزوايا مستديرة متناسقة على شبكة 24×24.
struct GlassIcon: View {
    let symbol: String
    var tint: Color = AppColors.accent
    var size: CGFloat = 28
    var renderingMode: SymbolRenderingMode = .hierarchical

    @ScaledMetric(relativeTo: .body) private var scaleFactor: CGFloat = 1.0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var effectiveSize: CGFloat {
        size * min(max(scaleFactor, 0.9), 1.45)
    }

    private var cornerRadius: CGFloat {
        effectiveSize * 0.30
    }

    var body: some View {
        let s = effectiveSize
        let r = cornerRadius
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)

        ZStack {
            // Back layer: vibrant glowing gradient accent shape offset behind
            shape
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.95), tint.opacity(0.62)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: s * 0.90, height: s * 0.90)
                .offset(x: -s * 0.08, y: s * 0.08)
                .shadow(color: tint.opacity(colorScheme == .dark ? 0.45 : 0.30), radius: s * 0.22, x: 0, y: 2)

            // Foreground layer: thick smooth frosted glass
            ZStack {
                if !reduceTransparency {
                    shape.fill(.ultraThinMaterial)
                }

                shape.fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.24), tint.opacity(0.22)]
                            : [Color.white.opacity(0.84), tint.opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

                // Soft inner glow
                shape
                    .strokeBorder(tint.opacity(colorScheme == .dark ? 0.30 : 0.18), lineWidth: 2)
                    .blur(radius: 1.5)
                    .clipShape(shape)

                // 1px luminous white specular highlight along top-leading edges
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.65 : 0.96),
                                Color.white.opacity(0.18),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .frame(width: s, height: s)

            // Foreground SF Symbol
            Image(systemName: symbol)
                .font(.system(size: s * 0.48, weight: .semibold, design: .rounded))
                .symbolRenderingMode(renderingMode)
                .foregroundStyle(colorScheme == .dark ? Color.white : tint)
        }
        .frame(width: s, height: s)
        .accessibilityHidden(true)
    }
}

#Preview("GlassIcon") {
    HStack(spacing: 16) {
        GlassIcon(symbol: "house.fill", tint: .indigo, size: 36)
        GlassIcon(symbol: "repeat.circle.fill", tint: .teal, size: 36)
        GlassIcon(symbol: "checklist", tint: .blue, size: 36)
        GlassIcon(symbol: "target", tint: .purple, size: 36)
        GlassIcon(symbol: "bell.fill", tint: .orange, size: 36)
    }
    .padding()
}
