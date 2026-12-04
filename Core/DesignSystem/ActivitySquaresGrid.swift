import SwiftUI

/// مربع واحد في المخطط. intensity: ‏nil = يوم مستقبلي (فارغ)، 0 = لا إنجاز، 1 = إنجاز كامل
struct ActivitySquare: Identifiable {
    let date: Date
    let intensity: Double?
    var id: Date { date }
}

/// مخطط مربعات الأيام: 7 صفوف (أيام الأسبوع) وأعمدة (أسابيع)
struct ActivitySquaresGrid: View {
    let squares: [ActivitySquare]
    var tint: Color = AppColors.accent
    var size: CGFloat = 16
    var spacing: CGFloat = 4

    private var averageCompletion: Int {
        let values = squares.compactMap(\.intensity)
        guard !values.isEmpty else { return 0 }
        return Int((values.reduce(0, +) / Double(values.count) * 100).rounded())
    }

    var body: some View {
        LazyHGrid(
            rows: Array(repeating: GridItem(.fixed(size), spacing: spacing), count: 7),
            spacing: spacing
        ) {
            ForEach(squares) { square in
                RoundedRectangle(cornerRadius: AppRadius.activityCell, style: .continuous)
                    .fill(color(for: square.intensity))
                    .overlay {
                        if square.intensity == 0 {
                            RoundedRectangle(cornerRadius: AppRadius.activityCell, style: .continuous)
                                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
                        }
                    }
                    .frame(width: size, height: size)
            }
        }
        .frame(height: size * 7 + spacing * 6, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("مخطط الإنجاز اليومي")
        .accessibilityValue("متوسط الإنجاز \(averageCompletion)٪")
    }

    private func color(for intensity: Double?) -> Color {
        guard let intensity else { return .clear }
        if intensity <= 0 { return Color.secondary.opacity(0.12) }
        return tint.opacity(0.25 + 0.75 * min(intensity, 1))
    }
}

#Preview {
    ActivitySquaresGrid(squares: (0..<84).map { index in
        ActivitySquare(
            date: Calendar.current.date(byAdding: .day, value: index, to: .now) ?? .now,
            intensity: index > 80 ? nil : Double(index % 5) / 4
        )
    })
    .padding()
}
