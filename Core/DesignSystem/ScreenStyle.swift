import SwiftUI
#if os(iOS)
import UIKit
#endif

/// تصنيف حجم النافذة على macOS لتغيير بنية التخطيط بذكاء بدلاً من مجرد تمديد العناصر.
enum MacWorkspaceSizeClass {
    case compact   // < 720pt
    case medium    // 720pt ..< 1040pt
    case expanded  // >= 1040pt

    init(width: CGFloat) {
        if width < 720 {
            self = .compact
        } else if width < 1040 {
            self = .medium
        } else {
            self = .expanded
        }
    }
}

extension View {
    /// الخلفية الموحدة للشاشات المتكيّفة مع الهوية اللونية المختارة.
    func appScreenBackground() -> some View {
        modifier(AppScreenBackgroundModifier())
    }

    /// هوامش ومساحة محتوى متكيفة مع المنصة وحجم الشاشة (تحترم Safe Area وشريط التبويب).
    func appScreenContent(maxWidth: CGFloat = .infinity) -> some View {
        #if os(iOS)
        padding(.horizontal, AppSpacing.screenPadding)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.xl + 56)
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
        #else
        padding(.horizontal, AppSpacing.screenPadding)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
        #endif
    }

    /// شريط تنقل أصلي لنظامي iOS وmacOS مع دعم التمرير والسلوك التكيفي.
    func appNativeNavigation(
        _ title: String,
        displayMode: AppNavigationDisplayMode = .automatic
    ) -> some View {
        #if os(iOS)
        // اسم الصفحة تعرضه الجزيرة الزجاجية العامة من الجذر، فنترك عنوان الشريط فارغاً.
        self
            .navigationTitle("")
            .navigationBarTitleDisplayMode(displayMode.uiKitMode)
        #else
        self.navigationTitle(title)
        #endif
    }

    /// ترويسة ورقة الإضافة والتعديل: نخفي شريط النظام بالكامل ونرسم بدله جزيرة زجاجية
    /// للعنوان مع زر إغلاق وزر حفظ دائريين، بدون خلفية ولا خط فاصل.
    func appIslandSheetHeader(
        _ title: String,
        canSave: Bool,
        onCancel: @escaping () -> Void,
        onSave: @escaping () -> Void
    ) -> some View {
        #if os(iOS)
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                SheetIslandHeader(title: title, canSave: canSave, onCancel: onCancel, onSave: onSave)
            }
        #else
        self.navigationTitle(title)
        #endif
    }

    /// ترويسة جزيرة عائمة موحدة للنوافذ الفرعية والتقارير وشاشات القراءة والأذكار.
    func appIslandInformationalHeader<Trailing: View>(
        _ title: String,
        onClose: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) -> some View {
        #if os(iOS)
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                InformationalIslandHeader(title: title, onClose: onClose, trailing: trailing)
            }
        #else
        self.navigationTitle(title)
        #endif
    }

    /// مظهر الأوراق السفلية المتدرجة (Stacked Sheet) على iPhone: بدون detents مخصصة حتى تتراجع الصفحة الخلفية وتصغر تلقائياً.
    func appSheetPresentation(cornerRadius: CGFloat = 28) -> some View {
        #if os(iOS)
        self
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(cornerRadius)
        #else
        self
        #endif
    }
}

enum AppNavigationDisplayMode {
    case automatic
    case inline
    case large

    #if os(iOS)
    var uiKitMode: NavigationBarItem.TitleDisplayMode {
        switch self {
        case .automatic: .automatic
        case .inline: .inline
        case .large: .large
        }
    }
    #endif
}

#if os(iOS)
private struct SheetIslandHeader: View {
    let title: String
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    @Environment(AppTheme.self) private var theme

    var body: some View {
        ZStack {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .padding(.horizontal, 20)
                .frame(height: 40)
                .appControlSurface(shape: Capsule())

            HStack {
                cancelButton

                Spacer()

                saveButton
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            LinearGradient(
                colors: [AppColors.screenBackground, AppColors.screenBackground.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var cancelButton: some View {
        if theme.visualTheme != .classic, #available(iOS 26.0, *) {
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AppColors.accent)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel("إلغاء")
        } else {
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AppColors.accent)
                    .frame(width: 44, height: 44)
                    .modifier(AppGlassSurface(shape: Circle()))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إلغاء")
        }
    }

    @ViewBuilder
    private var saveButton: some View {
        if theme.visualTheme != .classic, #available(iOS 26.0, *) {
            Button(action: onSave) {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(canSave ? AppColors.accent : .secondary)
            .frame(minWidth: 44, minHeight: 44)
            .disabled(!canSave)
            .accessibilityLabel("حفظ")
        } else {
            Button(action: onSave) {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        canSave ? AppColors.accent : Color.secondary.opacity(0.35),
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
            .accessibilityLabel("حفظ")
        }
    }
}
private struct InformationalIslandHeader<Trailing: View>: View {
    let title: String
    let onClose: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    @Environment(AppTheme.self) private var theme

    var body: some View {
        ZStack {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .padding(.horizontal, 20)
                .frame(height: 40)
                .appControlSurface(shape: Capsule())

            HStack {
                if theme.visualTheme != .classic, #available(iOS 26.0, *) {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppColors.accent)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("إغلاق")
                } else {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppColors.accent)
                            .frame(width: 44, height: 44)
                            .modifier(AppGlassSurface(shape: Circle()))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("إغلاق")
                }

                Spacer()

                trailing()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            LinearGradient(
                colors: [AppColors.screenBackground, AppColors.screenBackground.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }
}
#endif

private struct AppScreenBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background {
                AmbientBackground()
            }
    }
}
