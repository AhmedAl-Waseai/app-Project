import Foundation

/// تصنيف النية في صندوق النوايا (غير ملزم، للتنظيم السريع فقط).
nonisolated enum IntentionCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case learning
    case reading
    case activity
    case course
    case organization
    case project
    case habit
    case goal
    case general

    var id: String { rawValue }

    func title(isEnglish: Bool = AppLanguage.current() == .english) -> String {
        switch self {
        case .learning:     return isEnglish ? "Learning" : "تعلّم"
        case .reading:      return isEnglish ? "Reading" : "قراءة"
        case .activity:     return isEnglish ? "Activity" : "نشاط"
        case .course:       return isEnglish ? "Course" : "دورة"
        case .organization: return isEnglish ? "Organize" : "ترتيب"
        case .project:      return isEnglish ? "Project" : "مشروع"
        case .habit:        return isEnglish ? "Habit" : "عادة"
        case .goal:         return isEnglish ? "Goal" : "هدف"
        case .general:      return isEnglish ? "Idea" : "فكرة"
        }
    }

    var systemImage: String {
        switch self {
        case .learning:     return "graduationcap.fill"
        case .reading:      return "book.fill"
        case .activity:     return "figure.walk"
        case .course:       return "play.rectangle.fill"
        case .organization: return "tray.full.fill"
        case .project:      return "folder.fill"
        case .habit:        return "repeat"
        case .goal:         return "target"
        case .general:      return "lightbulb.fill"
        }
    }
}

/// حالة مراجعة النية — تفرّق بوضوح بين الفكرة غير الملزمة والكيان المحوّل.
nonisolated enum IntentionReviewStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case unreviewed
    case kept
    case converted
    case archived

    var id: String { rawValue }

    func title(isEnglish: Bool = AppLanguage.current() == .english) -> String {
        switch self {
        case .unreviewed: return isEnglish ? "New" : "جديدة"
        case .kept:       return isEnglish ? "Kept as Idea" : "محفوظة كفكرة"
        case .converted:  return isEnglish ? "Converted" : "تم التحويل"
        case .archived:   return isEnglish ? "Archived" : "مؤرشفة"
        }
    }
}

/// نوع الكيان الذي حُوّلت إليه النية عند قرار المستخدم.
nonisolated enum IntentionConversionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case task
    case goal
    case habit
    case reading
    case learning
    case project

    var id: String { rawValue }

    func title(isEnglish: Bool = AppLanguage.current() == .english) -> String {
        switch self {
        case .task:     return isEnglish ? "Task" : "مهمة"
        case .goal:     return isEnglish ? "Goal" : "هدف"
        case .habit:    return isEnglish ? "Habit" : "عادة"
        case .reading:  return isEnglish ? "Book / Reading" : "قراءة / كتاب"
        case .learning: return isEnglish ? "Course / Learning" : "تعلّم / دورة"
        case .project:  return isEnglish ? "Project" : "مشروع"
        }
    }
}

/// عنصر في صندوق النوايا — فكرة أو رغبة غير ملزمة لا تفرض موعداً أو مدة.
nonisolated struct IntentionItem: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var notes: String = ""
    var category: IntentionCategory = .general
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var reviewStatus: IntentionReviewStatus = .unreviewed
    /// مرجع التحويل لمنع التكرار والاحتساب المزدوج عند تحويل النية لنشاط فعلي.
    var convertedEntityID: UUID? = nil
    var convertedEntityKind: IntentionConversionKind? = nil
    var convertedAt: Date? = nil
    var isArchived: Bool = false

    var isConverted: Bool {
        convertedEntityID != nil && convertedEntityKind != nil
    }
}

/// مخزن صندوق النوايا (UserDefaults Codable) — لا يمنح XP ولا ينشئ ActivityEvent.
nonisolated enum IntentionsInboxStore {
    static let storageKey = "personalos.intentions.inbox.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [IntentionItem] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([IntentionItem].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.createdAt > $1.createdAt }
    }

    static func saveAll(_ items: [IntentionItem], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: storageKey)
        }
    }

    @discardableResult
    static func add(
        title: String,
        notes: String = "",
        category: IntentionCategory = .general,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> IntentionItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var items = loadAll(defaults: defaults)
        let item = IntentionItem(
            title: trimmed,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            createdAt: now,
            updatedAt: now,
            reviewStatus: .unreviewed
        )
        items.insert(item, at: 0)
        saveAll(items, defaults: defaults)
        return item
    }

    static func update(_ updated: IntentionItem, now: Date = .now, defaults: UserDefaults = .standard) {
        var items = loadAll(defaults: defaults)
        guard let idx = items.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        copy.updatedAt = now
        items[idx] = copy
        saveAll(items, defaults: defaults)
    }

    static func keepWithoutConverting(id: UUID, now: Date = .now, defaults: UserDefaults = .standard) {
        var items = loadAll(defaults: defaults)
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        guard !items[idx].isConverted else { return }
        items[idx].reviewStatus = .kept
        items[idx].isArchived = false
        items[idx].updatedAt = now
        saveAll(items, defaults: defaults)
    }

    /// يسجل مرجع التحويل لمنع إنشاء نسخ مكررة عند محاولة التحويل مرة أخرى.
    @discardableResult
    static func markConverted(
        id: UUID,
        entityID: UUID,
        kind: IntentionConversionKind,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> Bool {
        var items = loadAll(defaults: defaults)
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return false }
        // منع التحويل المزدوج لنفس النية
        if items[idx].isConverted {
            return false
        }
        items[idx].reviewStatus = .converted
        items[idx].convertedEntityID = entityID
        items[idx].convertedEntityKind = kind
        items[idx].convertedAt = now
        items[idx].updatedAt = now
        saveAll(items, defaults: defaults)
        return true
    }

    static func canConvert(id: UUID, defaults: UserDefaults = .standard) -> Bool {
        guard let item = loadAll(defaults: defaults).first(where: { $0.id == id }) else { return false }
        return !item.isConverted && !item.isArchived
    }

    static func archive(id: UUID, now: Date = .now, defaults: UserDefaults = .standard) {
        var items = loadAll(defaults: defaults)
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isArchived = true
        items[idx].reviewStatus = .archived
        items[idx].updatedAt = now
        saveAll(items, defaults: defaults)
    }

    static func restore(id: UUID, now: Date = .now, defaults: UserDefaults = .standard) {
        var items = loadAll(defaults: defaults)
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isArchived = false
        items[idx].reviewStatus = items[idx].isConverted ? .converted : .kept
        items[idx].updatedAt = now
        saveAll(items, defaults: defaults)
    }

    static func delete(id: UUID, defaults: UserDefaults = .standard) {
        var items = loadAll(defaults: defaults)
        items.removeAll { $0.id == id }
        saveAll(items, defaults: defaults)
    }

    static func activeItems(defaults: UserDefaults = .standard) -> [IntentionItem] {
        loadAll(defaults: defaults).filter { !$0.isArchived }
    }

    static func archivedItems(defaults: UserDefaults = .standard) -> [IntentionItem] {
        loadAll(defaults: defaults).filter(\.isArchived)
    }

    static func unreviewedCount(defaults: UserDefaults = .standard) -> Int {
        loadAll(defaults: defaults).filter { !$0.isArchived && $0.reviewStatus == .unreviewed }.count
    }

    static func mergeFromBackup(_ incoming: [IntentionItem], defaults: UserDefaults = .standard) -> Int {
        var existing = loadAll(defaults: defaults)
        var existingIDs = Set(existing.map(\.id))
        var added = 0
        for item in incoming where !existingIDs.contains(item.id) {
            existing.append(item)
            existingIDs.insert(item.id)
            added += 1
        }
        if added > 0 {
            saveAll(existing, defaults: defaults)
        }
        return added
    }
}
