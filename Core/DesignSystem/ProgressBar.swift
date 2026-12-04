import SwiftUI

/// A rounded progress bar that reads correctly in RTL and stays visible in
/// both light and dark mode.
struct ProgressBar: View {
    let fraction: Double
    var tint: Color = AppColors.accent
    var height: CGFloat = 8

    private var clamped: Double {
        min(max(fraction, 0), 1)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.13))

                if clamped > 0 {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.68), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: proxy.size.width * clamped)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

#Preview("ProgressBar") {
    VStack(spacing: AppSpacing.md) {
        ProgressBar(fraction: 0, tint: .indigo)
        ProgressBar(fraction: 0.35, tint: .indigo)
        ProgressBar(fraction: 1, tint: .indigo, height: 9)
    }
    .padding()
}
