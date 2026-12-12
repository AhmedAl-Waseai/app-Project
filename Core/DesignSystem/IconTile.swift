import SwiftUI

/// A rounded, tinted square containing an SF Symbol.
/// Automatically renders `GlassIcon` in Frost and Aurora themes while preserving Classic.
struct IconTile: View {
    let systemImage: String
    var tint: Color = AppColors.accent
    var size: CGFloat = 36
    var iconFont: Font = AppTypography.rowTitle
    var backgroundOpacity: Double = 0.12

    @Environment(AppTheme.self) private var theme

    var body: some View {
        if theme.visualTheme == .classic {
            Image(systemName: systemImage)
                .font(iconFont)
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(
                    tint.opacity(backgroundOpacity),
                    in: RoundedRectangle(cornerRadius: AppRadius.iconTile, style: .continuous)
                )
        } else {
            GlassIcon(symbol: systemImage, tint: tint, size: size)
        }
    }
}

#Preview("IconTile") {
    HStack(spacing: AppSpacing.sm) {
        IconTile(systemImage: "checkmark.circle.fill", tint: .orange)
        IconTile(systemImage: "chart.bar.xaxis", tint: .indigo, size: 34, iconFont: .subheadline)
    }
    .padding()
    .environment(AppTheme.preview())
}
