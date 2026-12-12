import Foundation

/// تفضيلات شريط التنقل على macOS، كقيم نقية قابلة للاختبار.
///
/// تُخزَّن القيم كنص مفصول بفواصل حتى يقرأها `@AppStorage` مباشرة، مع إبقاء
/// قواعد التطبيع والترتيب خارج الواجهة حتى لا تتكرر في أكثر من مكان.
@MainActor
enum MacSidebarPreferences {
    /// ترتيب أقسام المفضلة حسب ترتيب الوحدات المعتمد، مع إزالة أي تكرار.
    static func normalizedPinned(_ sections: [AppSection]) -> [AppSection] {
        let unique = Set(sections)
        return AppSection.allCases.filter { unique.contains($0) }
    }

    static func parseSections(_ raw: String) -> [AppSection] {
        let values = raw
            .split(separator: ",", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        return normalizedPinned(values.compactMap(AppSection.init(rawValue:)))
    }

    static func encodeSections(_ sections: [AppSection]) -> String {
        normalizedPinned(sections).map(\.rawValue).joined(separator: ",")
    }

    /// إضافة/إزالة قسم من المفضلة وإرجاع النص الجاهز للتخزين.
    static func togglingPinned(_ section: AppSection, raw: String) -> String {
        var sections = parseSections(raw)
        if let index = sections.firstIndex(of: section) {
            sections.remove(at: index)
        } else {
            sections.append(section)
        }
        return encodeSections(sections)
    }

    static func isPinned(_ section: AppSection, raw: String) -> Bool {
        parseSections(raw).contains(section)
    }

    static func parseGroups(_ raw: String) -> Set<AppSectionGroup> {
        Set(
            raw
                .split(separator: ",", omittingEmptySubsequences: true)
                .compactMap { AppSectionGroup(rawValue: String($0).trimmingCharacters(in: .whitespacesAndNewlines)) }
        )
    }

    static func encodeGroups(_ groups: Set<AppSectionGroup>) -> String {
        AppSectionGroup.allCases
            .filter { groups.contains($0) }
            .map(\.rawValue)
            .joined(separator: ",")
    }

    static func togglingGroup(_ group: AppSectionGroup, raw: String) -> String {
        var groups = parseGroups(raw)
        if groups.contains(group) {
            groups.remove(group)
        } else {
            groups.insert(group)
        }
        return encodeGroups(groups)
    }

    static func isGroupCollapsed(_ group: AppSectionGroup, raw: String) -> Bool {
        parseGroups(raw).contains(group)
    }

    /// الأقسام الظاهرة داخل مجموعة، بعد استبعاد ما ظهر في المفضلة.
    static func visibleSections(
        in group: AppSectionGroup,
        pinnedRaw: String,
        collapsedRaw: String
    ) -> [AppSection] {
        guard !isGroupCollapsed(group, raw: collapsedRaw) else { return [] }
        let pinned = Set(parseSections(pinnedRaw))
        return group.sections.filter { !pinned.contains($0) }
    }

    static func loadPinnedSections(defaults: UserDefaults = .standard) -> [AppSection] {
        parseSections(defaults.string(forKey: AppSettingsKeys.macSidebarPinnedSections) ?? "")
    }

    static func savePinnedSections(_ sections: [AppSection], defaults: UserDefaults = .standard) {
        defaults.set(encodeSections(sections), forKey: AppSettingsKeys.macSidebarPinnedSections)
    }

    static func loadCollapsedGroups(defaults: UserDefaults = .standard) -> Set<AppSectionGroup> {
        parseGroups(defaults.string(forKey: AppSettingsKeys.macSidebarCollapsedGroups) ?? "")
    }

    static func saveCollapsedGroups(_ groups: Set<AppSectionGroup>, defaults: UserDefaults = .standard) {
        defaults.set(encodeGroups(groups), forKey: AppSettingsKeys.macSidebarCollapsedGroups)
    }

    static func loadLastSection(defaults: UserDefaults = .standard) -> AppSection? {
        guard let raw = defaults.string(forKey: AppSettingsKeys.macLastSection) else { return nil }
        return AppSection(rawValue: raw)
    }

    static func saveLastSection(_ section: AppSection, defaults: UserDefaults = .standard) {
        defaults.set(section.rawValue, forKey: AppSettingsKeys.macLastSection)
    }

    static func loadSidebarVisible(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: AppSettingsKeys.macSidebarVisible) == nil {
            return true
        }
        return defaults.bool(forKey: AppSettingsKeys.macSidebarVisible)
    }

    static func saveSidebarVisible(_ isVisible: Bool, defaults: UserDefaults = .standard) {
        defaults.set(isVisible, forKey: AppSettingsKeys.macSidebarVisible)
    }
}
