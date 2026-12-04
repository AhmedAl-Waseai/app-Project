import SwiftUI

/// زر إنجاز موحّد للعادات والمهام مع حركة نبض واهتزاز لطيف.
struct CompletionButton: View {
    let isDone: Bool
    var tint: Color = AppColors.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isDone ? tint : AppColors.secondaryText)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isDone)
                .scaleEffect(isDone ? 1.04 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isDone)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: isDone)
        .accessibilityLabel(isDone ? "إلغاء الإنجاز" : "تم الإنجاز")
    }
}
