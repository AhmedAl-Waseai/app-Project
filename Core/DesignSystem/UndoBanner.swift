import SwiftUI

/// شريط صغير يظهر بعد الحذف ويتيح التراجع قبل أن يختفي.
struct UndoBanner: View {
    let message: String
    let onUndo: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "trash")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(message)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: AppSpacing.xs)

            Button("تراجع", action: onUndo)
                .font(.subheadline.weight(.semibold))

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إخفاء")
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm + 2)
        .background(.regularMaterial, in: Capsule(style: .continuous))
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        .shadow(
            color: .black.opacity(AppElevation.floatingOpacity),
            radius: AppElevation.floatingRadius,
            x: 0,
            y: AppElevation.floatingY
        )
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    UndoBanner(message: "حُذفت «قراءة»", onUndo: {}, onDismiss: {})
        .padding()
}
