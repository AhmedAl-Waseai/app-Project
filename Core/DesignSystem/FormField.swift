import SwiftUI

/// A labelled input for custom (non-`Form`) layouts.
///
/// Native `Form` sections continue to be the default for editors. This
/// component is for card-style layouts that need one consistent field shell.
struct FormField<Content: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)

            content()
                .padding(.horizontal, AppSpacing.sm + 2)
                .padding(.vertical, AppSpacing.sm)
                .background(
                    AppColors.cardBackground,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(AppColors.cardStroke, lineWidth: 1)
                }

            if let hint {
                Text(hint)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
    }
}

#Preview("FormField") {
    @Previewable @State var text = "قراءة 20 دقيقة"

    return FormField(title: "اسم العادة", hint: "اكتب اسماً قصيراً وواضحاً.") {
        TextField("مثال: قراءة 20 دقيقة", text: $text)
            .textFieldStyle(.plain)
    }
    .padding()
}
