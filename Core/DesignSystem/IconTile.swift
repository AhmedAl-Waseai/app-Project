import SwiftUI

/// A rounded, tinted square containing an SF Symbol.
struct IconTile: View {
    let systemImage: String
    var tint: Color = AppColors.accent
    var size: CGFloat = 36
    var iconFont: Font = AppTypography.rowTitle
    var backgroundOpacity: Double = 0.12

    var body: some View {
        Image(systemName: systemImage)
            .font(iconFont)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(
                tint.opacity(backgroundOpacity),
                in: RoundedRectangle(cornerRadius: AppRadius.iconTile, style: .continuous)
            )
    }
}

#Preview("IconTile") {
    HStack(spacing: AppSpacing.sm) {
        IconTile(systemImage: "checkmark.circle.fill", tint: .orange)
        IconTile(systemImage: "chart.bar.xaxis", tint: .indigo, size: 34, iconFont: .subheadline)
    }
    .padding()
}
