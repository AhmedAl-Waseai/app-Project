import SwiftUI

/// شريحة واحدة في صف «فهمت:». كل شريحة قابلة للضغط لتعديل ما فُهم.
struct UnderstandingChip: Identifiable {
    let id: String
    var title: String
    var systemImage: String? = nil
    var tint: Color = AppColors.accent
    var isActive: Bool = true
    let action: () -> Void
}

/// صف «فهمت:» الذي يعرض كل ما استخرجه المحلل قبل الحفظ. لا يظهر إن لم يُفهم شيء.
struct UnderstandingChips: View {
    var chips: [UnderstandingChip]
    var title: String = "فهمت:"

    var body: some View {
        if !chips.isEmpty {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(chips) { chip in
                            Button(action: chip.action) {
                                HStack(spacing: 5) {
                                    if let systemImage = chip.systemImage {
                                        Image(systemName: systemImage)
                                            .font(.caption2.weight(.bold))
                                    }
                                    Text(chip.title)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 9, weight: .bold))
                                        .opacity(0.65)
                                }
                                .foregroundStyle(chip.tint)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 32)
                                .background(chip.tint.opacity(chip.isActive ? 0.14 : 0.07), in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(chip.tint.opacity(chip.isActive ? 0.34 : 0.16), lineWidth: 1)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("تعديل \(chip.title)")
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
        }
    }
}
