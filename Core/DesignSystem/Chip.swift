import SwiftUI

/// A capsule label used for selectable options such as weekdays, presets,
/// suggested icons, and trend badges.
struct Chip: View {
    let title: String
    var systemImage: String? = nil
    var isSelected: Bool = false
    var tint: Color = AppColors.accent
    var font: Font = .caption.weight(.semibold)
    var horizontalPadding: CGFloat = 10
    var verticalPadding: CGFloat = 6
    var neutralOpacity: Double = 0.12

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(font)
            }

            Text(title)
                .font(font)
                .lineLimit(1)
        }
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .background(
            isSelected ? tint : Color.secondary.opacity(neutralOpacity),
            in: Capsule(style: .continuous)
        )
    }
}

#Preview("Chip") {
    VStack(spacing: AppSpacing.sm) {
        Chip(title: "كل يوم", isSelected: true, tint: .indigo)
        Chip(title: "أيام العمل")
        Chip(title: "قراءة", systemImage: "book.fill", isSelected: true, tint: .blue)
        Chip(title: "رياضة", systemImage: "figure.walk")
    }
    .padding()
}
