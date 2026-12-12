import Foundation

/// نوع المجموعة لتنظيم الأصول والموارد الشخصية.
nonisolated enum AssetCollectionKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case mixed = "mixed"
    case links = "links"
    case files = "files"
    case ideas = "ideas"
    case templates = "templates"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mixed: "متنوعة"
        case .links: "روابط"
        case .files: "ملفات"
        case .ideas: "أفكار"
        case .templates: "قوالب"
        }
    }

    var systemImage: String {
        switch self {
        case .mixed: "folder.fill"
        case .links: "link"
        case .files: "doc.fill"
        case .ideas: "lightbulb.fill"
        case .templates: "square.on.square"
        }
    }
}

/// عنصر أو أصل داخل مجموعة شخصية.
nonisolated struct CollectionAssetItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var detail: String = ""
    var urlString: String = ""
    var tags: [String] = []
    var createdAt: Date = .now
}

/// مجموعة شخصية لتنظيم الموارد والأصول وربطها بالأهداف.
nonisolated struct PersonalCollection: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var kind: AssetCollectionKind = .mixed
    var icon: String = "folder.fill"
    var linkedGoalID: UUID? = nil
    var items: [CollectionAssetItem] = []
    var updatedAt: Date = .now
}

/// مخزن المجموعات وتنظيم الأصول (المرحلة 9).
nonisolated enum CollectionsStore {
    static let storageKey = "personalos.collections.assets.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [PersonalCollection] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([PersonalCollection].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    static func saveAll(_ collections: [PersonalCollection], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(collections) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func upsert(_ collection: PersonalCollection, defaults: UserDefaults = .standard) {
        var list = loadAll(defaults: defaults)
        var updated = collection
        updated.updatedAt = .now
        if let idx = list.firstIndex(where: { $0.id == updated.id }) {
            list[idx] = updated
        } else {
            list.insert(updated, at: 0)
        }
        saveAll(list, defaults: defaults)
    }

    static func delete(id: UUID, defaults: UserDefaults = .standard) {
        var list = loadAll(defaults: defaults)
        list.removeAll { $0.id == id }
        saveAll(list, defaults: defaults)
    }

    static func addItem(_ item: CollectionAssetItem, to collectionID: UUID, defaults: UserDefaults = .standard) {
        var list = loadAll(defaults: defaults)
        guard let idx = list.firstIndex(where: { $0.id == collectionID }) else { return }
        list[idx].items.insert(item, at: 0)
        list[idx].updatedAt = .now
        saveAll(list, defaults: defaults)
    }

    static func unlinkGoal(id goalID: UUID, defaults: UserDefaults = .standard) {
        var list = loadAll(defaults: defaults)
        var changed = false
        for i in list.indices where list[i].linkedGoalID == goalID {
            list[i].linkedGoalID = nil
            changed = true
        }
        if changed { saveAll(list, defaults: defaults) }
    }
}
