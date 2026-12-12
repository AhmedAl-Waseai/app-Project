import SwiftUI

/// مبدّل الثيم البصري (Classic / Frost / Aurora) بثلاث بطاقات معاينة حيّة ومصغّرة،
/// يطبّق التغيير فوراً عبر `AppTheme` دون إعادة تشغيل.
struct VisualThemePickerRow: View {
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            ForEach(AppVisualTheme.allCases) { visualTheme in
                themeCard(for: visualTheme)
            }
        }
        .padding(.vertical, 4)
    }

    private func themeCard(for visualTheme: AppVisualTheme) -> some View {
        let isSelected = theme.visualTheme == visualTheme
        let effectiveScheme = theme.appearance.colorScheme ?? colorScheme
        let tokens = ThemeTokens.resolve(
            for: visualTheme,
            colorScheme: effectiveScheme,
            colorIdentity: theme.colorIdentity
        )

        return Button {
            withAnimation(.snappy(duration: 0.25)) {
                theme.visualThemeRaw = visualTheme.rawValue
            }
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    thumbnailArtwork(for: visualTheme, tokens: tokens, effectiveScheme: effectiveScheme)
                        .frame(height: 82)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(
                                    isSelected ? theme.accent : tokens.cardStroke,
                                    lineWidth: isSelected ? 2.2 : 0.9
                                )
                        }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white, theme.accent)
                            .padding(6)
                    }
                }

                VStack(spacing: 1) {
                    Text(visualTheme.title)
                        .font(.caption.weight(isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? theme.accent : .primary)
                        .lineLimit(1)

                    Text(visualTheme.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("ثيم \(visualTheme.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func thumbnailArtwork(
        for visualTheme: AppVisualTheme,
        tokens: ThemeTokens,
        effectiveScheme: ColorScheme
    ) -> some View {
        ZStack {
            LinearGradient(
                colors: [tokens.canvasTop, tokens.canvasMid, tokens.canvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            switch visualTheme {
            case .classic:
                RadialGradient(
                    colors: [tokens.ambientPrimary, .clear],
                    center: .topTrailing,
                    startRadius: 2,
                    endRadius: 65
                )
            case .frost:
                RadialGradient(
                    colors: [tokens.ambientPrimary, .clear],
                    center: UnitPoint(x: 0.25, y: 0.18),
                    startRadius: 2,
                    endRadius: 72
                )
            case .aurora:
                ZStack {
                    Capsule()
                        .fill(tokens.ambientPrimary)
                        .frame(width: 90, height: 26)
                        .rotationEffect(.degrees(-22))
                        .offset(x: -14, y: -16)
                        .blur(radius: 14)

                    Capsule()
                        .fill(tokens.ambientSecondary)
                        .frame(width: 84, height: 24)
                        .rotationEffect(.degrees(18))
                        .offset(x: 16, y: 12)
                        .blur(radius: 14)
                }
            }

            // Miniature card + pill button preview
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(theme.accent)
                        .frame(width: 10, height: 10)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(tokens.primaryText.opacity(0.75))
                        .frame(width: 34, height: 5)
                    Spacer(minLength: 0)
                }

                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(tokens.secondaryText.opacity(0.42))
                    .frame(width: 48, height: 4)

                HStack(spacing: 4) {
                    Capsule()
                        .fill(theme.accent.opacity(visualTheme == .aurora ? 0.85 : 0.90))
                        .frame(width: 24, height: 8)
                    Capsule()
                        .fill(tokens.elevatedFill)
                        .frame(width: 18, height: 8)
                }
            }
            .padding(8)
            .background(
                tokens.cardFill,
                in: RoundedRectangle(cornerRadius: visualTheme == .frost ? 13 : 10, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: visualTheme == .frost ? 13 : 10, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [tokens.cardTopHighlight, tokens.cardStroke],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            }
            .padding(10)
        }
        .environment(\.colorScheme, effectiveScheme)
    }
}
