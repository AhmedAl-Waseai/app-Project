import SwiftUI

/// Gradient identity card used by the dashboard hero and the weekly report
/// summary. The decorative circle and corner geometry are parameters so both
/// screens keep their current proportions.
struct HeroCard<Content: View>: View {
    var gradient: LinearGradient = AppGradient.hero
    var padding: CGFloat = 20
    var decorDiameter: CGFloat = 150
    var decorOffset: CGSize = CGSize(width: 55, height: -70)
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .foregroundStyle(.white)
            .background(gradient)
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(.white.opacity(0.08))
                    .frame(width: decorDiameter, height: decorDiameter)
                    .offset(x: decorOffset.width, y: decorOffset.height)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.hero, style: .continuous))
            .shadow(
                color: AppColors.accent.opacity(0.28),
                radius: AppElevation.heroRadius,
                x: 0,
                y: AppElevation.heroY
            )
    }
}

#Preview("HeroCard") {
    HeroCard {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("صباح الخير")
                .font(AppTypography.screenTitle)
            Text("إنجاز اليوم 4 من 7")
                .font(AppTypography.body)
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding()
}
