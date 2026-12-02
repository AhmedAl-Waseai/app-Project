import SwiftUI

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColors.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppSpacing.cardCorner, style: .continuous))
    }
}

extension View {
    /// نمط البطاقة الموحّد لكل الوحدات
    func appCard() -> some View {
        modifier(CardStyle())
    }
}
