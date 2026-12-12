import Foundation

/// لقطة تاريخية للمراجعة المسائية (اختيارية ومحايدة بدون لوم).
nonisolated struct EveningReviewSnapshot: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var dayKey: String
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var tasksDone: Int
    var tasksTotal: Int
    var habitsDone: Int
    var habitsTotal: Int
    var autoSummary: String
    var userReflectionNote: String = ""
    var tomorrowSuggestion: String? = nil
}

nonisolated enum EveningReviewStore {
    static let storageKey = "personalos.evening_review.snapshots.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [EveningReviewSnapshot] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([EveningReviewSnapshot].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.dayKey > $1.dayKey }
    }

    static func saveAll(_ snapshots: [EveningReviewSnapshot], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshots) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func snapshot(for dayKey: String, defaults: UserDefaults = .standard) -> EveningReviewSnapshot? {
        loadAll(defaults: defaults).first { $0.dayKey == dayKey }
    }

    @discardableResult
    static func upsert(
        dayKey: String,
        tasksDone: Int,
        tasksTotal: Int,
        habitsDone: Int,
        habitsTotal: Int,
        autoSummary: String,
        userReflectionNote: String,
        tomorrowSuggestion: String?,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> EveningReviewSnapshot {
        var all = loadAll(defaults: defaults)
        let trimmedNote = userReflectionNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = all.firstIndex(where: { $0.dayKey == dayKey }) {
            all[idx].tasksDone = tasksDone
            all[idx].tasksTotal = tasksTotal
            all[idx].habitsDone = habitsDone
            all[idx].habitsTotal = habitsTotal
            all[idx].autoSummary = autoSummary
            all[idx].userReflectionNote = trimmedNote
            all[idx].tomorrowSuggestion = tomorrowSuggestion
            all[idx].updatedAt = now
            let updated = all[idx]
            saveAll(all, defaults: defaults)
            return updated
        }

        let created = EveningReviewSnapshot(
            dayKey: dayKey,
            createdAt: now,
            updatedAt: now,
            tasksDone: tasksDone,
            tasksTotal: tasksTotal,
            habitsDone: habitsDone,
            habitsTotal: habitsTotal,
            autoSummary: autoSummary,
            userReflectionNote: trimmedNote,
            tomorrowSuggestion: tomorrowSuggestion
        )
        all.insert(created, at: 0)
        saveAll(all, defaults: defaults)
        return created
    }

    static func mergeFromBackup(_ incoming: [EveningReviewSnapshot], defaults: UserDefaults = .standard) -> Int {
        var existing = loadAll(defaults: defaults)
        var existingDays = Set(existing.map(\.dayKey))
        var added = 0
        for item in incoming where !existingDays.contains(item.dayKey) {
            existing.append(item)
            existingDays.insert(item.dayKey)
            added += 1
        }
        if added > 0 {
            saveAll(existing, defaults: defaults)
        }
        return added
    }
}
