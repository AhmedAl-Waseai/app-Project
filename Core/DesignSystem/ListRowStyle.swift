import SwiftUI

extension View {
    /// شكل صفوف القوائم المرن: بدون فواصل افتراضية للبطاقات أو الرؤوس.
    func appListRow() -> some View {
        self
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(
                top: AppSpacing.xs,
                leading: AppSpacing.screenPadding,
                bottom: AppSpacing.xs,
                trailing: AppSpacing.screenPadding
            ))
    }

    /// صف مضغوط داخل قائمة مجمّعة احترافية مع فاصل دقيق.
    func appCompactRow(showsSeparator: Bool = true) -> some View {
        self
            .listRowSeparator(showsSeparator ? .visible : .hidden)
            .listRowSeparatorTint(AppColors.rowSeparator)
            .listRowBackground(AppColors.cardBackground)
            .listRowInsets(EdgeInsets(
                top: 6,
                leading: AppSpacing.md,
                bottom: 6,
                trailing: AppSpacing.md
            ))
    }
}
