import Foundation

/// حالات التنفيذ المعتمدة — تميّز بوضوح بين الإنجاز، عدم التنفيذ، التأجيل، الإلغاء، التعثر، والتخطي.
nonisolated enum ActivityExecutionState: String, Codable, CaseIterable, Identifiable, Sendable {
    case completed
    case notExecuted
    case deferred
    case cancelled
    case blocked
    case skipped

    var id: String { rawValue }

    func title(isEnglish: Bool = AppLanguage.current() == .english) -> String {
        switch self {
        case .completed:   return isEnglish ? "Completed" : "مكتمل"
        case .notExecuted: return isEnglish ? "Not Executed" : "لم يُنفّذ"
        case .deferred:    return isEnglish ? "Deferred" : "مؤجّل"
        case .cancelled:   return isEnglish ? "Cancelled" : "ملغى"
        case .blocked:     return isEnglish ? "Blocked" : "متعثر / معلّق"
        case .skipped:     return isEnglish ? "Skipped" : "تم التخطي"
        }
    }

    var systemImage: String {
        switch self {
        case .completed:   return "checkmark.circle.fill"
        case .notExecuted: return "circle.slash"
        case .deferred:    return "calendar.badge.clock"
        case .cancelled:   return "xmark.circle"
        case .blocked:     return "exclamationmark.triangle"
        case .skipped:     return "forward.circle"
        }
    }
}

/// نوع النشاط القابل للتنفيذ والمراجعة.
nonisolated enum ReflectionActivityDomain: String, Codable, CaseIterable, Identifiable, Sendable {
    case task
    case habit
    case goal
    case milestone
    case routine
    case learning
    case reading
    case focus

    var id: String { rawValue }

    func title(isEnglish: Bool = AppLanguage.current() == .english) -> String {
        switch self {
        case .task:      return isEnglish ? "Task" : "مهمة"
        case .habit:     return isEnglish ? "Habit" : "عادة"
        case .goal:      return isEnglish ? "Goal" : "هدف"
        case .milestone: return isEnglish ? "Milestone" : "مرحلة هدف"
        case .routine:   return isEnglish ? "Routine" : "روتين"
        case .learning:  return isEnglish ? "Learning" : "تعلّم"
        case .reading:   return isEnglish ? "Reading" : "قراءة"
        case .focus:     return isEnglish ? "Focus" : "تركيز"
        }
    }
}

/// أسباب التعثر وعدم التنفيذ الجاهزة (تُعرض حسب نوع النشاط).
nonisolated enum ExecutionPresetReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case noTime
    case lowEnergy
    case forgot
    case harderThanExpected
    case missingInfo
    case waitingOnSomeone
    case scheduleConflict
    case prioritiesChanged
    case unrealisticPlan
    case circumstances

    var id: String { rawValue }

    func title(isEnglish: Bool = AppLanguage.current() == .english) -> String {
        switch self {
        case .noTime:             return isEnglish ? "Not enough time" : "لم يكن لدي وقت"
        case .lowEnergy:          return isEnglish ? "Low energy" : "انخفاض الطاقة"
        case .forgot:             return isEnglish ? "Forgot" : "نسيت"
        case .harderThanExpected: return isEnglish ? "Harder than expected" : "النشاط أصعب من المتوقع"
        case .missingInfo:        return isEnglish ? "Missing information" : "نقص المعلومات"
        case .waitingOnSomeone:   return isEnglish ? "Waiting on someone" : "انتظار شخص آخر"
        case .scheduleConflict:   return isEnglish ? "Schedule conflict" : "تعارض في الجدول"
        case .prioritiesChanged:  return isEnglish ? "Priorities changed" : "تغير الأولويات"
        case .unrealisticPlan:    return isEnglish ? "Plan was unrealistic" : "الخطة غير واقعية"
        case .circumstances:      return isEnglish ? "Circumstances didn't allow" : "الظروف لم تسمح"
        }
    }

    /// أسباب مناسبة لنوع النشاط بدلاً من قائمة جامدة موحدة.
    static func reasons(for domain: ReflectionActivityDomain) -> [ExecutionPresetReason] {
        switch domain {
        case .task:
            return [.noTime, .prioritiesChanged, .waitingOnSomeone, .missingInfo, .scheduleConflict, .lowEnergy, .harderThanExpected, .circumstances]
        case .habit, .routine:
            return [.lowEnergy, .forgot, .noTime, .scheduleConflict, .circumstances, .unrealisticPlan]
        case .goal, .milestone:
            return [.prioritiesChanged, .unrealisticPlan, .harderThanExpected, .missingInfo, .waitingOnSomeone, .noTime, .circumstances]
        case .learning, .reading:
            return [.lowEnergy, .noTime, .harderThanExpected, .missingInfo, .circumstances, .forgot]
        case .focus:
            return [.lowEnergy, .scheduleConflict, .circumstances, .harderThanExpected, .noTime]
        }
    }
}

/// مصدر المعلومة: يميّز بوضوح بين ما أدخله المستخدم وما استنتجه التحليل.
nonisolated enum ReflectionSourceKind: String, Codable, Equatable, Sendable {
    case userEntered
    case analyticalInference
    case probability
}

/// سجل سبب عدم التنفيذ أو التعثر أو الملاحظة اللاحقة.
nonisolated struct ExecutionReflectionEntry: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var entityID: UUID
    var domain: ReflectionActivityDomain
    var dayKey: String
    var state: ActivityExecutionState
    var presetReasons: [ExecutionPresetReason] = []
    var note: String = ""
    var sourceKind: ReflectionSourceKind = .userEntered
    var confidence: Double? = nil
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
}

/// مخزن أسباب التعثر والملاحظات — لا يمنح XP ولا يخصمه ولا ينشئ `ActivityEvent`.
nonisolated enum ExecutionReflectionStore {
    static let storageKey = "personalos.execution.reflections.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [ExecutionReflectionEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([ExecutionReflectionEntry].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    static func saveAll(_ entries: [ExecutionReflectionEntry], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: storageKey)
        }
    }

    @discardableResult
    static func record(
        entityID: UUID,
        domain: ReflectionActivityDomain,
        dayKey: String,
        state: ActivityExecutionState,
        presetReasons: [ExecutionPresetReason] = [],
        note: String = "",
        sourceKind: ReflectionSourceKind = .userEntered,
        confidence: Double? = nil,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> ExecutionReflectionEntry {
        var entries = loadAll(defaults: defaults)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = entries.firstIndex(where: { $0.entityID == entityID && $0.domain == domain && $0.dayKey == dayKey }) {
            entries[idx].state = state
            entries[idx].presetReasons = Array(Set(presetReasons)).sorted { $0.rawValue < $1.rawValue }
            if !trimmedNote.isEmpty {
                entries[idx].note = trimmedNote
            }
            entries[idx].sourceKind = sourceKind
            entries[idx].confidence = confidence
            entries[idx].updatedAt = now
            let updated = entries[idx]
            saveAll(entries, defaults: defaults)
            return updated
        }

        let entry = ExecutionReflectionEntry(
            entityID: entityID,
            domain: domain,
            dayKey: dayKey,
            state: state,
            presetReasons: Array(Set(presetReasons)).sorted { $0.rawValue < $1.rawValue },
            note: trimmedNote,
            sourceKind: sourceKind,
            confidence: confidence,
            createdAt: now,
            updatedAt: now
        )
        entries.insert(entry, at: 0)
        saveAll(entries, defaults: defaults)
        return entry
    }

    static func updateNote(id: UUID, note: String, now: Date = .now, defaults: UserDefaults = .standard) {
        var entries = loadAll(defaults: defaults)
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[idx].updatedAt = now
        saveAll(entries, defaults: defaults)
    }

    static func entries(
        for entityID: UUID,
        domain: ReflectionActivityDomain? = nil,
        defaults: UserDefaults = .standard
    ) -> [ExecutionReflectionEntry] {
        loadAll(defaults: defaults).filter {
            $0.entityID == entityID && (domain == nil || $0.domain == domain)
        }
    }

    static func latestEntry(
        for entityID: UUID,
        dayKey: String? = nil,
        defaults: UserDefaults = .standard
    ) -> ExecutionReflectionEntry? {
        loadAll(defaults: defaults).first {
            $0.entityID == entityID && (dayKey == nil || $0.dayKey == dayKey)
        }
    }

    static func entries(on dayKey: String, defaults: UserDefaults = .standard) -> [ExecutionReflectionEntry] {
        loadAll(defaults: defaults).filter { $0.dayKey == dayKey }
    }

    static func reasonFrequency(
        withinDays days: Int = 30,
        asOf today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> [(reason: ExecutionPresetReason, count: Int)] {
        let cutoff = today.adding(days: -max(1, days - 1)).rawValue
        var counts: [ExecutionPresetReason: Int] = [:]
        for entry in loadAll(defaults: defaults) where entry.dayKey >= cutoff && entry.sourceKind == .userEntered {
            for reason in entry.presetReasons {
                counts[reason, default: 0] += 1
            }
        }
        return counts
            .map { (reason: $0.key, count: $0.value) }
            .sorted { $0.count > $1.count }
    }

    static func deleteEntries(for entityID: UUID, defaults: UserDefaults = .standard) {
        var entries = loadAll(defaults: defaults)
        entries.removeAll { $0.entityID == entityID }
        saveAll(entries, defaults: defaults)
    }

    static func mergeFromBackup(_ incoming: [ExecutionReflectionEntry], defaults: UserDefaults = .standard) -> Int {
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
