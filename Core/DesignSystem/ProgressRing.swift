import SwiftUI

/// مؤشر دائري للتقدّم (0...1)
struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 10
    var tint: Color = AppColors.accent
    var showsPercentage: Bool = true
    var trackOpacity: Double = 0.15

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(trackOpacity), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: clamped)

            if showsPercentage {
                Text("\(Int((clamped * 100).rounded()))%")
                    .font(AppTypography.metric)
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .snappy, value: clamped)
            }
        }
        .padding(lineWidth / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(!showsPercentage)
        .accessibilityLabel("نسبة الإنجاز")
        .accessibilityValue("\(Int((clamped * 100).rounded()))٪")
    }
}

#Preview {
    ProgressRing(progress: 0.65)
        .frame(width: 100, height: 100)
        .padding()
}
