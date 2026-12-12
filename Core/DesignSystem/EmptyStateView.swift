import SwiftUI

/// حالة الفراغ الأساسية: تصميم هادئ يوجّه المستخدم نحو الإجراء الأول أو زر الإضافة.
struct EmptyStateView: View {
    let title: String
    let systemImage: String
    let description: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    @Environment(AppTheme.self) private var theme

    var body: some View {
        ContentUnavailableView {
            VStack(spacing: AppSpacing.sm) {
                if theme.visualTheme != .classic {
                    GlassIcon(symbol: systemImage, tint: AppColors.accent, size: 46)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(AppColors.accent)
                }
                Text(title)
            }
        } description: {
            VStack(spacing: AppSpacing.xs) {
                Text(description)
                #if os(iOS)
                Text("أو اضغط على زر + بالأسفل للبدء السريع")
                    .font(.caption)
                    .foregroundStyle(AppColors.accent)
                    .padding(.top, 2)
                #endif
            }
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .appPrimaryButtonStyle()
            }
        }
    }
}

/// حالة فراغ مخصصة عند عدم وجود نتائج بحث، مع اقتراح وزر مسح سريع.
struct SearchEmptyStateView: View {
    let query: String
    let onClear: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("لا توجد نتائج لـ «\(query)»", systemImage: "magnifyingglass")
        } description: {
            Text("تحقّق من الإملاء أو جرّب كلمة بحث أقصر.")
        } actions: {
            Button("مسح البحث", action: onClear)
                .appSecondaryButtonStyle()
        }
    }
}

#Preview("EmptyStateView") {
    EmptyStateView(
        title: "لا توجد عادات بعد",
        systemImage: "checkmark.circle",
        description: "العادات الصغيرة المتكررة تصنع فرقاً كبيراً. ابدأ بواحدة.",
        actionTitle: "إضافة عادة",
        action: {}
    )
}
