import SwiftUI
#if os(iOS)
import UIKit
#endif

/// شريط حفظ يظهر فوق لوحة المفاتيح فقط. يبقي زر الحفظ في متناول الإبهام
/// أثناء الكتابة، من دون تغيير الأزرار الزجاجية العلوية للورقة.
struct KeyboardSaveBar: View {
    var title: String = "حفظ"
    var systemImage: String = "checkmark"
    var tint: Color = AppColors.accent
    var canSave: Bool
    var isSaving: Bool = false
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Spacer(minLength: 0)

            Button(action: action) {
                HStack(spacing: 7) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.bold))
                    Text(isSaving ? "جارٍ الحفظ…" : title)
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(minHeight: 44)
                .background(
                    canSave && !isSaving ? tint : AppColors.secondaryText.opacity(0.35),
                    in: Capsule()
                )
                .shadow(color: canSave && !isSaving ? tint.opacity(0.38) : .clear, radius: 8, y: 2)
            }
            .buttonStyle(.plain)
            .disabled(!canSave || isSaving)
            .accessibilityLabel(title)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppColors.rowSeparator)
                .frame(height: 1)
        }
    }
}

extension View {
    /// يضيف شريط الحفظ فوق لوحة المفاتيح على iOS، ولا يفعل شيئاً على macOS.
    func keyboardSaveBar(
        title: String = "حفظ",
        systemImage: String = "checkmark",
        tint: Color = AppColors.accent,
        canSave: Bool,
        isSaving: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        #if os(iOS)
        modifier(
            KeyboardSaveBarModifier(
                title: title,
                systemImage: systemImage,
                tint: tint,
                canSave: canSave,
                isSaving: isSaving,
                action: action
            )
        )
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct KeyboardSaveBarModifier: ViewModifier {
    let title: String
    let systemImage: String
    let tint: Color
    let canSave: Bool
    let isSaving: Bool
    let action: () -> Void

    @State private var isKeyboardVisible = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isKeyboardVisible {
                    KeyboardSaveBar(
                        title: title,
                        systemImage: systemImage,
                        tint: tint,
                        canSave: canSave,
                        isSaving: isSaving,
                        action: action
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                withAnimation(.snappy(duration: 0.22)) { isKeyboardVisible = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                withAnimation(.snappy(duration: 0.22)) { isKeyboardVisible = false }
            }
            .onDisappear {
                isKeyboardVisible = false
            }
    }
}
#endif
