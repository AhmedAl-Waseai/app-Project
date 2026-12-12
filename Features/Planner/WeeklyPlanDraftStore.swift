import Foundation

/// عنصر مقترح داخل مسودة الخطة الأسبوعية (لا يُطبّق تلقائياً على مهام/عادات المستخدم).
nonisolated struct WeeklyPlanSuggestion: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var itemID: UUID
    var sourceType: PlannedItemSourceType
    var title: String
    var suggestedDayKey: String
    var suggestedStartMinute: Int?
    /// `nil` عندما لا تكون المدة معروفة — لا نخترع مدة غير موجودة.
    var estimatedDurationMinutes: Int?
    var isPinnedCommitment: Bool = false
    var isExcluded: Bool = false
}

/// مسودة الخطة الأسبوعية القابلة للمراجعة والتعديل والاعتماد الصريح.
nonisolated struct WeeklyPlanDraft: Identifiable, Codable, Equatable, Sendable {
    var id: String { weekKey }
    var weekKey: String
    var startDayKey: String
    var isApproved: Bool = false
    var approvedAt: Date? = nil
    var suggestions: [WeeklyPlanSuggestion] = []
    var availableMinutesTotal: Int = 0
    var plannedMinutesTotal: Int = 0
    var updatedAt: Date = .now
}

/// مخزن مسودات الخطط الأسبوعية (UserDefaults Codable بدون تعديل AppSchema).
nonisolated enum WeeklyPlanDraftStore {
    static let storageKey = "personalos.weekly_plan.drafts.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [WeeklyPlanDraft] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([WeeklyPlanDraft].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.startDayKey > $1.startDayKey }
    }

    static func saveAll(_ drafts: [WeeklyPlanDraft], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(drafts) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func draft(for weekKey: String, defaults: UserDefaults = .standard) -> WeeklyPlanDraft? {
        loadAll(defaults: defaults).first { $0.weekKey == weekKey }
    }

    static func saveDraft(_ draft: WeeklyPlanDraft, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        var updated = draft
        updated.updatedAt = .now
        if let idx = all.firstIndex(where: { $0.weekKey == draft.weekKey }) {
            all[idx] = updated
        } else {
            all.insert(updated, at: 0)
        }
        saveAll(Array(all.prefix(26)), defaults: defaults)
    }

    static func toggleExclude(suggestionID: UUID, in weekKey: String, defaults: UserDefaults = .standard) {
        guard var current = draft(for: weekKey, defaults: defaults),
              let idx = current.suggestions.firstIndex(where: { $0.id == suggestionID }) else { return }
        current.suggestions[idx].isExcluded.toggle()
        current.isApproved = false
        saveDraft(current, defaults: defaults)
    }

    static func togglePin(suggestionID: UUID, in weekKey: String, defaults: UserDefaults = .standard) {
        guard var current = draft(for: weekKey, defaults: defaults),
              let idx = current.suggestions.firstIndex(where: { $0.id == suggestionID }) else { return }
        current.suggestions[idx].isPinnedCommitment.toggle()
        saveDraft(current, defaults: defaults)
    }

    static func moveSuggestion(
        suggestionID: UUID,
        toDayKey: String,
        startMinute: Int?,
        in weekKey: String,
        defaults: UserDefaults = .standard
    ) {
        guard var current = draft(for: weekKey, defaults: defaults),
              let idx = current.suggestions.firstIndex(where: { $0.id == suggestionID }) else { return }
        current.suggestions[idx].suggestedDayKey = toDayKey
        current.suggestions[idx].suggestedStartMinute = startMinute
        current.isApproved = false
        saveDraft(current, defaults: defaults)
    }

    static func approveDraft(weekKey: String, defaults: UserDefaults = .standard) -> WeeklyPlanDraft? {
        guard var current = draft(for: weekKey, defaults: defaults) else { return nil }
        current.isApproved = true
        current.approvedAt = .now
        saveDraft(current, defaults: defaults)
        return current
    }

    @discardableResult
    static func mergeFromBackup(_ incoming: [WeeklyPlanDraft], defaults: UserDefaults = .standard) -> Int {
        var existing = loadAll(defaults: defaults)
        var added = 0
        for item in incoming {
            if let idx = existing.firstIndex(where: { $0.weekKey == item.weekKey }) {
                if item.updatedAt > existing[idx].updatedAt {
                    existing[idx] = item
                }
            } else {
                existing.append(item)
                added += 1
            }
        }
        saveAll(existing, defaults: defaults)
        return added
    }
}
