import SwiftUI
import Observation

/// Runtime source of truth for appearance, layout ordering, and app icon settings.
///
/// `UserDefaults` remains the persistence layer and keeps the existing keys
/// (`appAccent`, `appAppearance`, `appTextSize`) along with layout customization keys.
/// This object mirrors those values, writes them back, and lets SwiftUI observe changes immediately.
@MainActor
@Observable
final class AppTheme {
    static let shared = AppTheme()

    var accentName: String {
        didSet { persist() }
    }

    var visualThemeRaw: String {
        didSet { persist() }
    }

    var colorIdentityRaw: String {
        didSet { persist() }
    }

    var appearanceName: String {
        didSet { persist() }
    }

    var textSizeName: String {
        didSet { persist() }
    }

    var sectionOrderRaw: [String] {
        didSet { persist() }
    }

    var pinnedWorkspacesRaw: [String] {
        didSet { persist() }
    }

    var dashboardCardOrderRaw: [String] {
        didSet { persist() }
    }

    var hiddenDashboardCardsRaw: Set<String> {
        didSet { persist() }
    }

    var selectedAppIconRaw: String {
        didSet { persist() }
    }

    @ObservationIgnored private let persists: Bool

    init(
        accentName: String? = nil,
        visualThemeRaw: String? = nil,
        colorIdentityRaw: String? = nil,
        appearanceName: String? = nil,
        textSizeName: String? = nil,
        sectionOrderRaw: [String]? = nil,
        pinnedWorkspacesRaw: [String]? = nil,
        dashboardCardOrderRaw: [String]? = nil,
        hiddenDashboardCardsRaw: Set<String>? = nil,
        selectedAppIconRaw: String? = nil,
        persists: Bool = true
    ) {
        let defaults = UserDefaults.standard
        self.accentName = accentName ?? defaults.string(forKey: AppSettingsKeys.accent) ?? ""
        self.visualThemeRaw = visualThemeRaw
            ?? defaults.string(forKey: AppSettingsKeys.visualTheme)
            ?? AppVisualTheme.classic.rawValue
        self.colorIdentityRaw = colorIdentityRaw
            ?? defaults.string(forKey: AppSettingsKeys.colorIdentity)
            ?? AppColorIdentity.emeraldTeal.rawValue
        self.appearanceName = appearanceName
            ?? defaults.string(forKey: AppSettingsKeys.appearance)
            ?? AppAppearance.system.rawValue
        self.textSizeName = textSizeName
            ?? defaults.string(forKey: AppSettingsKeys.textSize)
            ?? AppTextSize.standard.rawValue

        let savedSections = sectionOrderRaw
            ?? defaults.stringArray(forKey: AppSettingsKeys.sectionOrder)
            ?? AppSection.allCases.map(\.rawValue)
        self.sectionOrderRaw = AppCustomizationLogic.normalizeSections(savedSections).map(\.rawValue)

        let savedPinned = pinnedWorkspacesRaw
            ?? defaults.stringArray(forKey: AppSettingsKeys.pinnedWorkspaces)
            ?? [AppSection.goals.rawValue, AppSection.analytics.rawValue]
        self.pinnedWorkspacesRaw = savedPinned

        let savedCards = dashboardCardOrderRaw
            ?? defaults.stringArray(forKey: AppSettingsKeys.dashboardCardOrder)
            ?? DashboardCardID.defaultOrder.map(\.rawValue)
        self.dashboardCardOrderRaw = AppCustomizationLogic.normalizeDashboardCards(savedCards).map(\.rawValue)

        let savedHidden = hiddenDashboardCardsRaw
            ?? Set(defaults.stringArray(forKey: AppSettingsKeys.hiddenDashboardCards) ?? [])
        self.hiddenDashboardCardsRaw = savedHidden

        self.selectedAppIconRaw = selectedAppIconRaw
            ?? defaults.string(forKey: AppSettingsKeys.selectedAppIcon)
            ?? AppIconOption.primary.rawValue

        self.persists = persists
    }

    var visualTheme: AppVisualTheme {
        AppVisualTheme(rawValue: visualThemeRaw) ?? .classic
    }

    var colorIdentity: AppColorIdentity {
        AppColorIdentity(rawValue: colorIdentityRaw) ?? .emeraldTeal
    }

    /// Resolves the stored palette value, falling back to the active color identity's accent.
    var accent: Color {
        AppPalette(rawValue: accentName)?.color ?? colorIdentity.accent
    }

    var appearance: AppAppearance {
        AppAppearance(rawValue: appearanceName) ?? .system
    }

    var textSize: AppTextSize {
        AppTextSize(rawValue: textSizeName) ?? .standard
    }

    // MARK: - Navigation & Dashboard Layout

    var sectionOrder: [AppSection] {
        AppCustomizationLogic.normalizeSections(sectionOrderRaw)
    }

    var pinnedWorkspaces: [AppSection] {
        pinnedWorkspacesRaw.compactMap(AppSection.init(rawValue:)).filter(\.isWorkspaceDestination)
    }

    func isWorkspacePinned(_ section: AppSection) -> Bool {
        pinnedWorkspacesRaw.contains(section.rawValue)
    }

    func togglePinnedWorkspace(_ section: AppSection) {
        guard section.isWorkspaceDestination else { return }
        if let idx = pinnedWorkspacesRaw.firstIndex(of: section.rawValue) {
            pinnedWorkspacesRaw.remove(at: idx)
        } else {
            pinnedWorkspacesRaw.append(section.rawValue)
        }
    }

    var primaryIOSSections: [AppSection] {
        AppCustomizationLogic.splitIOSSections(sectionOrder, primaryCount: 3).primary
    }

    var overflowIOSSections: [AppSection] {
        AppCustomizationLogic.splitIOSSections(sectionOrder, primaryCount: 3).overflow
    }

    var dashboardCardOrder: [DashboardCardID] {
        AppCustomizationLogic.normalizeDashboardCards(dashboardCardOrderRaw)
    }

    var hiddenDashboardCards: Set<DashboardCardID> {
        Set(hiddenDashboardCardsRaw.compactMap(DashboardCardID.init(rawValue:)))
    }

    var visibleDashboardCards: [DashboardCardID] {
        let hidden = hiddenDashboardCards
        let visible = dashboardCardOrder.filter { !hidden.contains($0) }
        return visible.isEmpty ? [DashboardCardID.dayDeck] : visible
    }

    var selectedAppIcon: AppIconOption {
        AppIconOption(rawValue: selectedAppIconRaw) ?? .primary
    }

    func moveSections(from source: IndexSet, to destination: Int) {
        let updated = AppCustomizationLogic.moveElements(in: sectionOrder, from: source, to: destination)
        sectionOrderRaw = updated.map(\.rawValue)
    }

    func moveSection(at index: Int, direction: Int) {
        let updated = AppCustomizationLogic.moveElement(in: sectionOrder, at: index, direction: direction)
        sectionOrderRaw = updated.map(\.rawValue)
    }

    func resetSectionOrder() {
        sectionOrderRaw = AppSection.allCases.map(\.rawValue)
    }

    func moveDashboardCards(from source: IndexSet, to destination: Int) {
        let updated = AppCustomizationLogic.moveElements(in: dashboardCardOrder, from: source, to: destination)
        dashboardCardOrderRaw = updated.map(\.rawValue)
    }

    func moveDashboardCard(at index: Int, direction: Int) {
        let updated = AppCustomizationLogic.moveElement(in: dashboardCardOrder, at: index, direction: direction)
        dashboardCardOrderRaw = updated.map(\.rawValue)
    }

    func toggleDashboardCardVisibility(_ card: DashboardCardID) {
        let updated = AppCustomizationLogic.updatedHiddenCards(
            currentHidden: hiddenDashboardCards,
            toggling: card,
            allCards: dashboardCardOrder
        )
        hiddenDashboardCardsRaw = Set(updated.map(\.rawValue))
    }

    func isDashboardCardVisible(_ card: DashboardCardID) -> Bool {
        !hiddenDashboardCards.contains(card)
    }

    func resetDashboardCards() {
        dashboardCardOrderRaw = DashboardCardID.defaultOrder.map(\.rawValue)
        hiddenDashboardCardsRaw = []
    }

    func resetLayout() {
        resetSectionOrder()
        resetDashboardCards()
    }

    /// Restores all appearance and layout defaults.
    func reset() {
        visualThemeRaw = AppVisualTheme.classic.rawValue
        colorIdentityRaw = AppColorIdentity.emeraldTeal.rawValue
        accentName = ""
        appearanceName = AppAppearance.system.rawValue
        textSizeName = AppTextSize.standard.rawValue
        resetLayout()
    }

    private func persist() {
        guard persists else { return }
        let defaults = UserDefaults.standard
        defaults.set(accentName, forKey: AppSettingsKeys.accent)
        defaults.set(visualThemeRaw, forKey: AppSettingsKeys.visualTheme)
        defaults.set(colorIdentityRaw, forKey: AppSettingsKeys.colorIdentity)
        defaults.set(appearanceName, forKey: AppSettingsKeys.appearance)
        defaults.set(textSizeName, forKey: AppSettingsKeys.textSize)
        defaults.set(sectionOrderRaw, forKey: AppSettingsKeys.sectionOrder)
        defaults.set(pinnedWorkspacesRaw, forKey: AppSettingsKeys.pinnedWorkspaces)
        defaults.set(dashboardCardOrderRaw, forKey: AppSettingsKeys.dashboardCardOrder)
        defaults.set(Array(hiddenDashboardCardsRaw), forKey: AppSettingsKeys.hiddenDashboardCards)
        defaults.set(selectedAppIconRaw, forKey: AppSettingsKeys.selectedAppIcon)
    }
}


/// Applies the same user-selected appearance to every app window and surface.
/// Keep this at each scene root (main window, Settings window and menu-bar window)
/// so a separate macOS scene cannot silently fall back to the system appearance.
extension View {
    func appTheme(_ theme: AppTheme) -> some View {
        modifier(AppThemeModifier(theme: theme))
    }
}

private struct AppThemeModifier: ViewModifier {
    let theme: AppTheme

    func body(content: Content) -> some View {
        content
            .tint(theme.accent)
            .preferredColorScheme(theme.appearance.colorScheme)
            .appTextSize(theme.textSize)
    }
}

// MARK: - Previews

extension AppTheme {
    /// A deterministic, non-persisting theme for SwiftUI previews.
    ///
    /// It also becomes the accent source for previews so components that use
    /// `AppColors.accent` do not depend on the developer's saved settings.
    /// The override is only installed in Debug builds.
    static func preview(
        accent: String = AppPalette.indigo.rawValue,
        visualTheme: AppVisualTheme = .classic,
        appearance: AppAppearance = .light,
        textSize: AppTextSize = .standard
    ) -> AppTheme {
        let theme = AppTheme(
            accentName: accent,
            visualThemeRaw: visualTheme.rawValue,
            appearanceName: appearance.rawValue,
            textSizeName: textSize.rawValue,
            persists: false
        )
        #if DEBUG
        previewOverride = theme
        #endif
        return theme
    }
}

#if DEBUG
extension AppTheme {
    static var previewOverride: AppTheme?
    static var current: AppTheme { previewOverride ?? shared }
}
#else
extension AppTheme {
    static var current: AppTheme { shared }
}
#endif
