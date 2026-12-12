import SwiftUI

/// رقاقة معاينة قابلة للعرض والتفاعل ضمن صف الرقائق الحية في الإدخال السريع.
struct ParsedCaptureChip: Identifiable, Hashable {
    let id: String
    let title: String
    let systemImage: String
    let tint: Color
    var isInteractive: Bool = false
}

/// صف الرقائق الحية (ParsedCaptureChipRow) لعرض ما استخرجه محلل الإدخال السريع
/// بشكل أفقي نظيف يدعم RTL وVoiceOver.
struct ParsedCaptureChipRow: View {
    let chips: [ParsedCaptureChip]
    var onTapChip: ((ParsedCaptureChip) -> Void)? = nil

    var body: some View {
        if !chips.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.xs + 2) {
                    ForEach(chips) { chip in
                        if chip.isInteractive, let onTapChip {
                            Button {
                                onTapChip(chip)
                            } label: {
                                chipLabel(chip)
                            }
                            .buttonStyle(.plain)
                        } else {
                            chipLabel(chip)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func chipLabel(_ chip: ParsedCaptureChip) -> some View {
        Label {
            Text(chip.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: chip.systemImage)
                .font(.system(size: DesignTokens.IconSize.xs, weight: .semibold))
        }
        .foregroundStyle(chip.tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(chip.tint.opacity(0.12), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(chip.tint.opacity(0.22), lineWidth: DesignTokens.Border.hairline)
        }
    }
}
