import Foundation

/// حالة الدورة أو المسار التعلّمي.
nonisolated enum LearningCourseStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case planned = "planned"
    case inProgress = "in_progress"
    case completed = "completed"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planned: "مخطط لها"
        case .inProgress: "قيد التعلّم"
        case .completed: "مكتملة"
        }
    }

    var systemImage: String {
        switch self {
        case .planned: "bookmark.fill"
        case .inProgress: "play.circle.fill"
        case .completed: "checkmark.seal.fill"
        }
    }
}

/// درس أو وحدة داخل دورة أو مهارة.
nonisolated struct LearningLesson: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var durationMinutes: Int = 20
    var isCompleted: Bool = false
    var note: String = ""
}

/// دورة تدريبية أو مسار مهارة مرتبط بالأهداف والعادات.
nonisolated struct LearningCourse: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var provider: String = ""
    var skillName: String = ""
    var status: LearningCourseStatus = .inProgress
    var lessons: [LearningLesson] = []
    var linkedGoalID: UUID? = nil
    var linkedHabitID: UUID? = nil
    var createdAt: Date = .now
    var updatedAt: Date = .now

    var completedLessonsCount: Int {
        lessons.filter(\.isCompleted).count
    }

    var completionFraction: Double {
        guard !lessons.isEmpty else { return status == .completed ? 1.0 : 0.0 }
        return Double(completedLessonsCount) / Double(lessons.count)
    }

    var totalMinutes: Int {
        lessons.reduce(0) { $0 + max(0, $1.durationMinutes) }
    }
}

/// نوع بطاقة المعرفة الشخصية.
nonisolated enum KnowledgeItemKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case note = "note"
    case highlight = "highlight"
    case quote = "quote"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .note: "ملاحظة"
        case .highlight: "تظليل"
        case .quote: "اقتباس"
        }
    }

    var systemImage: String {
        switch self {
        case .note: "note.text"
        case .highlight: "highlighter"
        case .quote: "quote.opening"
        }
    }
}

/// بطاقة معرفة شخصية (ملاحظة / تظليل / اقتباس) مرتبطة بالكتب أو الدورات أو الأهداف.
nonisolated struct KnowledgeEntry: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var kind: KnowledgeItemKind = .note
    var title: String
    var content: String
    var sourcePage: Int? = nil
    var tags: [String] = []
    var linkedBookID: UUID? = nil
    var linkedCourseID: UUID? = nil
    var linkedGoalID: UUID? = nil
    var createdAt: Date = .now
}

/// مخزن ومحرك التعلّم والمعرفة الشخصية (بدون تعديل مخطط SwiftData).
nonisolated enum LearningKnowledgeStore {
    static let coursesKey = "personalos.learning.courses.v1"
    static let knowledgeKey = "personalos.knowledge.entries.v1"

    // MARK: - Courses

    static func loadCourses(defaults: UserDefaults = .standard) -> [LearningCourse] {
        guard let data = defaults.data(forKey: coursesKey),
              let decoded = try? JSONDecoder().decode([LearningCourse].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    static func saveCourses(_ courses: [LearningCourse], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(courses) {
            defaults.set(data, forKey: coursesKey)
        }
    }

    static func upsertCourse(_ course: LearningCourse, defaults: UserDefaults = .standard) {
        var courses = loadCourses(defaults: defaults)
        var updated = course
        updated.updatedAt = .now
        if !updated.lessons.isEmpty {
            if updated.lessons.allSatisfy(\.isCompleted) {
                updated.status = .completed
            } else if updated.lessons.contains(where: \.isCompleted), updated.status == .planned {
                updated.status = .inProgress
            }
        }
        if let idx = courses.firstIndex(where: { $0.id == updated.id }) {
            courses[idx] = updated
        } else {
            courses.insert(updated, at: 0)
        }
        saveCourses(courses, defaults: defaults)
    }

    static func deleteCourse(id: UUID, defaults: UserDefaults = .standard) {
        var courses = loadCourses(defaults: defaults)
        courses.removeAll { $0.id == id }
        saveCourses(courses, defaults: defaults)

        var entries = loadKnowledge(defaults: defaults)
        var changed = false
        for i in entries.indices where entries[i].linkedCourseID == id {
            entries[i].linkedCourseID = nil
            changed = true
        }
        if changed { saveKnowledge(entries, defaults: defaults) }
    }

    @discardableResult
    static func toggleLesson(_ lessonID: UUID, in courseID: UUID, defaults: UserDefaults = .standard) -> LearningCourse? {
        var courses = loadCourses(defaults: defaults)
        guard let idx = courses.firstIndex(where: { $0.id == courseID }),
              let lIdx = courses[idx].lessons.firstIndex(where: { $0.id == lessonID }) else {
            return nil
        }
        courses[idx].lessons[lIdx].isCompleted.toggle()
        if !courses[idx].lessons.isEmpty {
            if courses[idx].lessons.allSatisfy(\.isCompleted) {
                courses[idx].status = .completed
            } else if courses[idx].lessons.contains(where: \.isCompleted) {
                courses[idx].status = .inProgress
            } else if courses[idx].status == .completed {
                courses[idx].status = .inProgress
            }
        }
        courses[idx].updatedAt = .now
        let updated = courses[idx]
        saveCourses(courses, defaults: defaults)
        return updated
    }

    // MARK: - Knowledge Entries

    static func loadKnowledge(defaults: UserDefaults = .standard) -> [KnowledgeEntry] {
        guard let data = defaults.data(forKey: knowledgeKey),
              let decoded = try? JSONDecoder().decode([KnowledgeEntry].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.createdAt > $1.createdAt }
    }

    static func saveKnowledge(_ entries: [KnowledgeEntry], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: knowledgeKey)
        }
    }

    static func upsertKnowledge(_ entry: KnowledgeEntry, defaults: UserDefaults = .standard) {
        var entries = loadKnowledge(defaults: defaults)
        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[idx] = entry
        } else {
            entries.insert(entry, at: 0)
        }
        saveKnowledge(entries, defaults: defaults)
    }

    static func deleteKnowledge(id: UUID, defaults: UserDefaults = .standard) {
        var entries = loadKnowledge(defaults: defaults)
        entries.removeAll { $0.id == id }
        saveKnowledge(entries, defaults: defaults)
    }

    static func searchKnowledge(
        query: String = "",
        kind: KnowledgeItemKind? = nil,
        bookID: UUID? = nil,
        courseID: UUID? = nil,
        goalID: UUID? = nil,
        defaults: UserDefaults = .standard
    ) -> [KnowledgeEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return loadKnowledge(defaults: defaults).filter { item in
            if let kind, item.kind != kind { return false }
            if let bookID, item.linkedBookID != bookID { return false }
            if let courseID, item.linkedCourseID != courseID { return false }
            if let goalID, item.linkedGoalID != goalID { return false }
            guard !q.isEmpty else { return true }
            return item.title.localizedStandardContains(q)
                || item.content.localizedStandardContains(q)
                || item.tags.contains(where: { $0.localizedStandardContains(q) })
        }
    }

    // MARK: - Orphan Cleanup

    static func unlinkGoal(id goalID: UUID, defaults: UserDefaults = .standard) {
        var courses = loadCourses(defaults: defaults)
        var courseChanged = false
        for i in courses.indices where courses[i].linkedGoalID == goalID {
            courses[i].linkedGoalID = nil
            courseChanged = true
        }
        if courseChanged { saveCourses(courses, defaults: defaults) }

        var entries = loadKnowledge(defaults: defaults)
        var entryChanged = false
        for i in entries.indices where entries[i].linkedGoalID == goalID {
            entries[i].linkedGoalID = nil
            entryChanged = true
        }
        if entryChanged { saveKnowledge(entries, defaults: defaults) }
    }

    static func unlinkHabit(id habitID: UUID, defaults: UserDefaults = .standard) {
        var courses = loadCourses(defaults: defaults)
        var changed = false
        for i in courses.indices where courses[i].linkedHabitID == habitID {
            courses[i].linkedHabitID = nil
            changed = true
        }
        if changed { saveCourses(courses, defaults: defaults) }
    }
}
