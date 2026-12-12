import SwiftUI
#if os(iOS)
import UIKit
#endif

/// وحدة التحكم الكاملة في المظهر والألوان وترتيب شريط التنقل وبطاقات الرئيسية وأيقونة التطبيق.
struct AppearanceCustomizationView: View {
    @Environment(AppTheme.self) private var theme
    @State private var iconAlertMessage: String?
    @State private var isUpdatingIcon = false

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { theme.appearance },
            set: { theme.appearanceName = $0.rawValue }
        )
    }

    private var textSizeBinding: Binding<AppTextSize> {
        Binding(
            get: { theme.textSize },
            set: { theme.textSizeName = $0.rawValue }
        )
    }

    var body: some View {
        Form {
            livePreviewSection
            themeAndColorsSection
            textSizeSection
            navigationOrderSection
            dashboardCardsSection
            appIconSection
            resetSection
        }
        .formStyle(.grouped)
        .navigationTitle("التحكم في المظهر")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .onAppear {
            syncSystemAppIcon()
        }
        #endif
        .alert("أيقونة التطبيق", isPresented: Binding(
            get: { iconAlertMessage != nil },
            set: { if !$0 { iconAlertMessage = nil } }
        )) {
            Button("حسناً", role: .cancel) {}
        } message: {
            Text(iconAlertMessage ?? "")
        }
    }

    // MARK: - 1. Live Preview

    private var livePreviewSection: some View {
        Section {
            HStack(spacing: AppSpacing.md) {
                appIconArtwork(for: theme.selectedAppIcon, size: 54, cornerRadius: 13)
                    .shadow(color: Color.black.opacity(0.14), radius: 6, y: 3)

                VStack(alignment: .leading, spacing: 4) {
                    Text("المظهر الحالي")
                        .font(.subheadline.weight(.bold))

                    Text("\(theme.appearance.title) · \(theme.textSize.title) · \(theme.selectedAppIcon.title)")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Label("\(theme.primaryIOSSections.count) في الشريط", systemImage: "menubar.rectangle")
                        Text("·")
                        Label("\(theme.visibleDashboardCards.count) بطاقات", systemImage: "rectangle.grid.1x2")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.accent)
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, AppSpacing.xs)
        } header: {
            Text("معاينة سريعة")
        }
    }

    // MARK: - 2. Theme & Colors

    @AppStorage(AppSettingsKeys.userDisplayName) private var userDisplayName: String = ""

    private var themeAndColorsSection: some View {
        Section {
            VisualThemePickerRow()

            Picker("الوضع", selection: appearanceBinding) {
                ForEach(AppAppearance.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Label("اسم الترحيب", systemImage: "person.text.rectangle")
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 12)
                TextField("مثال: عمار", text: $userDisplayName)
                    .multilineTextAlignment(.trailing)
                    .font(.subheadline)
            }

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text("هوية الألوان الكاملة")
                    .font(.subheadline.weight(.semibold))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(AppColorIdentity.allCases) { identity in
                            colorIdentityCard(identity)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text("تخصيص لون التمييز (اختياري)")
                    .font(.subheadline.weight(.medium))

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 50), spacing: AppSpacing.sm)],
                    spacing: AppSpacing.sm
                ) {
                    accentButton(name: "", color: theme.colorIdentity.accent, title: "لون الهوية")

                    ForEach(AppPalette.allCases) { palette in
                        accentButton(name: palette.rawValue, color: palette.color, title: palette.title)
                    }
                }
                .padding(.vertical, AppSpacing.xs)
            }
        } header: {
            Text("المظهر والهوية اللونية")
        } footer: {
            Text("اختر الهوية اللونية الكاملة لتغيير خلفية التطبيق والبطاقات والتوهج بالكامل، أو خصّص لون التمييز فقط.")
        }
    }

    private func colorIdentityCard(_ identity: AppColorIdentity) -> some View {
        let isSelected = theme.colorIdentity == identity

        return Button {
            withAnimation(.snappy) {
                theme.colorIdentityRaw = identity.rawValue
                theme.accentName = ""
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [identity.darkBackgroundTop, identity.darkBackgroundMid, identity.darkBackgroundBottom],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 108, height: 74)
                        .overlay(alignment: .bottom) {
                            HStack(spacing: 3) {
                                ForEach(Array(identity.previewSwatches.enumerated()), id: \.offset) { _, swatch in
                                    Capsule()
                                        .fill(swatch)
                                        .frame(height: 12)
                                }
                            }
                            .padding(6)
                            .background(identity.darkCardSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(identity.accent.opacity(0.45), lineWidth: 0.75)
                            }
                            .padding(6)
                        }
                        .overlay(alignment: .topLeading) {
                            Circle()
                                .trim(from: 0, to: 0.78)
                                .stroke(
                                    LinearGradient(
                                        colors: [identity.secondaryAccent, identity.accent],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))
                                .frame(width: 18, height: 18)
                                .padding(8)
                        }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white, identity.accent)
                            .padding(5)
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isSelected ? identity.accent : Color.primary.opacity(0.14), lineWidth: isSelected ? 2 : 0.75)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(identity.title)
                        .font(.caption.weight(isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? identity.accent : Color.primary)
                        .lineLimit(1)

                    Text(identity.subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(width: 108, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("هوية \(identity.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accentButton(name: String, color: Color, title: String) -> some View {
        let selected = theme.accentName == name

        return Button {
            withAnimation(.snappy) { theme.accentName = name }
        } label: {
            Circle()
                .fill(color)
                .frame(width: 36, height: 36)
                .overlay {
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                    }
                }
                .overlay {
                    Circle()
                        .strokeBorder(
                            selected ? Color.primary.opacity(0.85) : Color.primary.opacity(0.08),
                            lineWidth: selected ? 2 : 1
                        )
                        .padding(-4)
                }
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("لون \(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - 3. Text Size

    private var textSizeSection: some View {
        Section {
            Picker("حجم النص", selection: textSizeBinding) {
                ForEach(AppTextSize.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)

            Text("نموذج للنص بهذا الحجم. اضبط القراءة كما تناسبك.")
                .font(.subheadline)
                .foregroundStyle(AppColors.secondaryText)
                .padding(.vertical, AppSpacing.xs)
        } header: {
            Text("حجم الخط")
        }
    }

    // MARK: - 4. Navigation Bar Order

    private var navigationOrderSection: some View {
        let ordered = theme.sectionOrder

        return Section {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, section in
                let isPrimary = index < 3

                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: section.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(sectionTint(for: section))
                        .frame(width: 30, height: 30)
                        .background(sectionTint(for: section).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(section.title)
                            .font(.subheadline.weight(.semibold))

                        Text(
                            index == 0
                                ? "الشريط الرئيسي · وزر العودة من المجموعة الثانية"
                                : isPrimary
                                    ? "في الشريط الرئيسي"
                                    : index == 3
                                        ? "المجموعة الثانية · وزر التبديل من الشريط الرئيسي"
                                        : "في المجموعة الثانية"
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isPrimary || index == 3 ? AppColors.accent : AppColors.secondaryText)
                    }

                    Spacer(minLength: 4)

                    reorderButtons(
                        index: index,
                        count: ordered.count,
                        onMoveUp: {
                            withAnimation(.snappy) { theme.moveSection(at: index, direction: -1) }
                        },
                        onMoveDown: {
                            withAnimation(.snappy) { theme.moveSection(at: index, direction: 1) }
                        }
                    )
                }
                .padding(.vertical, 2)
            }
            .onMove { source, destination in
                withAnimation(.snappy) {
                    theme.moveSections(from: source, to: destination)
                }
            }

            Button("استعادة الترتيب الافتراضي للشريط", systemImage: "arrow.counterclockwise") {
                withAnimation(.snappy) {
                    theme.resetSectionOrder()
                }
            }
            .font(.subheadline)
        } header: {
            Text("ترتيب شريط التنقل")
        } footer: {
            Text("أول 3 أقسام تظهر في الشريط الرئيسي، والقسم الرابع يظهر كزر تبديل يفتح صفحته والمجموعة الثانية. وعند الانتقال للمجموعة الثانية يظهر القسم الأول كزر للعودة إليه وإلى الشريط الرئيسي. في Mac ينعكس نفس الترتيب على القائمة الجانبية.")
        }
    }

    // MARK: - 5. Dashboard Cards Order

    private var dashboardCardsSection: some View {
        let cards = theme.dashboardCardOrder

        return Section {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                let isVisible = theme.isDashboardCardVisible(card)

                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: card.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(cardTint(for: card))
                        .frame(width: 30, height: 30)
                        .background(cardTint(for: card).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .opacity(isVisible ? 1 : 0.45)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isVisible ? .primary : AppColors.secondaryText)

                        Text(card.subtitle)
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    reorderButtons(
                        index: index,
                        count: cards.count,
                        onMoveUp: {
                            withAnimation(.snappy) { theme.moveDashboardCard(at: index, direction: -1) }
                        },
                        onMoveDown: {
                            withAnimation(.snappy) { theme.moveDashboardCard(at: index, direction: 1) }
                        }
                    )

                    Toggle("", isOn: Binding(
                        get: { theme.isDashboardCardVisible(card) },
                        set: { _ in
                            withAnimation(.snappy) {
                                theme.toggleDashboardCardVisibility(card)
                            }
                        }
                    ))
                    .labelsHidden()
                    .accessibilityLabel("إظهار \(card.title)")
                }
                .padding(.vertical, 2)
            }
            .onMove { source, destination in
                withAnimation(.snappy) {
                    theme.moveDashboardCards(from: source, to: destination)
                }
            }

            Button("استعادة ترتيب البطاقات (النوم أخيراً)", systemImage: "arrow.counterclockwise") {
                withAnimation(.snappy) {
                    theme.resetDashboardCards()
                }
            }
            .font(.subheadline)
        } header: {
            Text("ترتيب بطاقات الشاشة الرئيسية")
        } footer: {
            Text("رتّب بطاقات الشاشة الرئيسية أو أخفِ ما لا تحتاجه. افتراضياً تكون بطاقة النوم في آخر الشاشة.")
        }
    }

    // MARK: - 6. App Icons

    private var appIconSection: some View {
        Section {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 98), spacing: AppSpacing.sm)],
                spacing: AppSpacing.sm
            ) {
                ForEach(AppIconOption.allCases) { option in
                    appIconCard(option)
                }
            }
            .padding(.vertical, AppSpacing.xs)
        } header: {
            Text("أيقونة التطبيق")
        } footer: {
            #if os(iOS)
            Text("اختر أيقونة التطبيق التي تناسب ذوقك وخلفيتك على الشاشة الرئيسية.")
            #else
            Text("يُطبّق تغيير أيقونة الشاشة الرئيسية على iPhone وiPad.")
            #endif
        }
    }

    private func appIconCard(_ option: AppIconOption) -> some View {
        let isSelected = theme.selectedAppIcon == option

        return Button {
            selectAppIcon(option)
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    appIconArtwork(for: option, size: 60, cornerRadius: 15)
                        .shadow(color: Color.black.opacity(0.12), radius: 5, y: 2)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white, AppColors.accent)
                            .offset(x: 4, y: -4)
                    }
                }

                VStack(spacing: 2) {
                    Text(option.title)
                        .font(.caption.weight(isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? AppColors.accent : .primary)
                        .lineLimit(1)

                    Text(option.subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .background(
                isSelected ? AppColors.accent.opacity(0.10) : AppColors.secondarySurface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected ? AppColors.accent : Color.clear,
                        lineWidth: 1.5
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isUpdatingIcon)
        .accessibilityLabel("أيقونة \(option.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func appIconArtwork(for option: AppIconOption, size: CGFloat, cornerRadius: CGFloat) -> some View {
        let colors = iconGradientColors(for: option)
        let fg = option == .midnight ? Color(red: 0.25, green: 0.83, blue: 0.68) : Color.white

        return ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .stroke(fg.opacity(0.28), lineWidth: size * 0.068)
                .frame(width: size * 0.55, height: size * 0.55)

            Circle()
                .trim(from: 0, to: 0.72)
                .stroke(fg, style: StrokeStyle(lineWidth: size * 0.068, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size * 0.55, height: size * 0.55)

            Image(systemName: "checkmark")
                .font(.system(size: size * 0.24, weight: .black))
                .foregroundStyle(fg)
        }
        .frame(width: size, height: size)
    }

    private func iconGradientColors(for option: AppIconOption) -> [Color] {
        switch option {
        case .primary:
            return [Color(red: 0.30, green: 0.32, blue: 0.91), Color(red: 0.37, green: 0.38, blue: 0.90)]
        case .pine:
            return [Color(red: 0.055, green: 0.486, blue: 0.400), Color(red: 0.094, green: 0.659, blue: 0.537)]
        case .midnight:
            return [Color(red: 0.063, green: 0.086, blue: 0.110), Color(red: 0.141, green: 0.188, blue: 0.243)]
        case .amber:
            return [Color(red: 0.851, green: 0.510, blue: 0.169), Color(red: 0.878, green: 0.322, blue: 0.376)]
        case .plum:
            return [Color(red: 0.365, green: 0.227, blue: 0.557), Color(red: 0.545, green: 0.510, blue: 0.878)]
        }
    }

    private func selectAppIcon(_ option: AppIconOption) {
        #if os(iOS)
        guard UIApplication.shared.supportsAlternateIcons else {
            theme.selectedAppIconRaw = option.rawValue
            iconAlertMessage = "هذا الجهاز لا يدعم تغيير أيقونة التطبيق."
            return
        }

        let targetName = option.alternateIconName
        guard UIApplication.shared.alternateIconName != targetName else {
            theme.selectedAppIconRaw = option.rawValue
            return
        }

        isUpdatingIcon = true
        UIApplication.shared.setAlternateIconName(targetName) { error in
            Task { @MainActor in
                isUpdatingIcon = false
                if let error {
                    iconAlertMessage = "تعذّر تغيير الأيقونة: \(error.localizedDescription)"
                } else {
                    theme.selectedAppIconRaw = option.rawValue
                }
            }
        }
        #else
        withAnimation(.snappy) {
            theme.selectedAppIconRaw = option.rawValue
        }
        #endif
    }

    private func syncSystemAppIcon() {
        #if os(iOS)
        let activeName = UIApplication.shared.alternateIconName ?? ""
        if theme.selectedAppIconRaw != activeName {
            theme.selectedAppIconRaw = activeName
        }
        #endif
    }

    // MARK: - 7. Reset All

    private var resetSection: some View {
        Section {
            Button("إعادة ضبط كل المظهر والتخصيص", role: .destructive) {
                withAnimation(.snappy) {
                    theme.reset()
                }
                selectAppIcon(.primary)
            }
        }
    }

    // MARK: - Helpers

    private func reorderButtons(
        index: Int,
        count: Int,
        onMoveUp: @escaping () -> Void,
        onMoveDown: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 4) {
            Button(action: onMoveUp) {
                Image(systemName: "chevron.up")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(index > 0 ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: 28, height: 28)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(index == 0)
            .accessibilityLabel("تحريك للأعلى")

            Button(action: onMoveDown) {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(index < count - 1 ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: 28, height: 28)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(index >= count - 1)
            .accessibilityLabel("تحريك للأسفل")
        }
    }

    private func sectionTint(for section: AppSection) -> Color {
        switch section {
        case .dashboard:   AppColors.accent
        case .planner:     DesignTokens.DomainColor.planner.color
        case .tasks:       AppColors.electricIndigo
        case .habits:      AppColors.brightTeal
        case .goals:       AppColors.goalPlum
        case .analytics:   DesignTokens.DomainColor.analytics.color
        case .sleep:       AppColors.sleepIndigo
        case .finance:     AppColors.financeSage
        case .library:     DesignTokens.DomainColor.library.color
        case .wellbeing:   DesignTokens.DomainColor.wellbeing.color
        case .collections: DesignTokens.DomainColor.collections.color
        }
    }

    private func cardTint(for card: DashboardCardID) -> Color {
        switch card {
        case .dayDeck:    AppColors.accent
        case .priorities: AppColors.electricIndigo
        case .execution:  AppColors.brightTeal
        case .finance:    AppColors.financeSage
        case .goalRunway: AppColors.goalPlum
        case .insights:   AppColors.luminousAmber
        case .sleep:      AppColors.sleepIndigo
        }
    }
}

#Preview {
    NavigationStack {
        AppearanceCustomizationView()
            .environment(AppTheme.preview())
    }
}
