import Foundation

/// أنماط التنفيذ الذكية للعادة (تسمح للعادة الواحدة بتتبع الوقت، التكرار، الصفحات، أو الوسائط).
enum HabitExecutionMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case simple = "simple"
    case duration = "duration"
    case repetition = "repetition"
    case bookPages = "book_pages"
    case media = "media"
    case adhkar = "adhkar"
    case recovery = "recovery"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .simple:     return "إنجاز مباشر"
        case .duration:   return "مؤقت ووقت منقضي"
        case .repetition: return "عداد تكرار"
        case .bookPages:  return "قراءة كتاب (صفحات)"
        case .media:      return "فيديوهات / دروس"
        case .adhkar:     return "أذكار وورد يومي"
        case .recovery:   return "تعافي من عادة ضارة"
        }
    }

    var systemImage: String {
        switch self {
        case .simple:     return "checkmark.circle.fill"
        case .duration:   return "timer"
        case .repetition: return "plus.circle.fill"
        case .bookPages:  return "book.pages.fill"
        case .media:      return "play.rectangle.fill"
        case .adhkar:     return "moon.stars.fill"
        case .recovery:   return "shield.lefthalf.filled"
        }
    }

    var defaultUnit: String {
        switch self {
        case .simple:     return ""
        case .duration:   return "دقيقة"
        case .repetition: return "مرة"
        case .bookPages:  return "صفحة"
        case .media:      return "فيديو"
        case .adhkar:     return "ذكر"
        case .recovery:   return "يوم"
        }
    }
}

/// إعدادات عادة القراءة والكتاب (بما فيها ملف PDF الاختياري ومؤقت التركيز).
struct BookHabitConfig: Codable, Equatable, Sendable {
    var bookTitle: String = ""
    var totalPages: Int? = nil
    var startPage: Int = 1
    var currentPage: Int = 1
    var useFocusTimer: Bool = true
    var focusMinutes: Int = 20
    var pdfFileName: String? = nil
    var lastPDFPageIndex: Int = 0

    var hasPDF: Bool {
        guard let pdfFileName else { return false }
        return !pdfFileName.isEmpty
    }

    var remainingPages: Int? {
        guard let totalPages, totalPages > 0 else { return nil }
        return max(totalPages - currentPage, 0)
    }

    var completionFraction: Double? {
        guard let totalPages, totalPages > 0 else { return nil }
        return min(max(Double(currentPage) / Double(totalPages), 0), 1)
    }
}

/// إعدادات عادة الوسائط (فيديوهات، دروس، حلقات).
struct MediaHabitConfig: Codable, Equatable, Sendable {
    var unitLabel: String = "فيديو"
    var totalItems: Int? = nil
    var completedItems: Int = 0
    var useFocusTimer: Bool = false
    var focusMinutes: Int = 25
}

/// نمط جدولة العادة (يدعم اليومي، أيام الأسبوع المحددة، والأسبوعي المرن).
enum HabitScheduleCadence: String, CaseIterable, Identifiable, Codable, Sendable {
    case daily = "daily"
    case scheduledWeekdays = "scheduled_weekdays"
    case flexibleWeekly = "flexible_weekly"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily:             return "يومي"
        case .scheduledWeekdays: return "أيام محددة"
        case .flexibleWeekly:    return "أسبوعي مرن"
        }
    }
}

/// النافذة الزمنية المفضلة لتنفيذ العادة.
enum HabitTimeWindow: String, CaseIterable, Identifiable, Codable, Sendable {
    case morning = "morning"
    case afternoon = "afternoon"
    case evening = "evening"
    case night = "night"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning:   return "الصباح (5 ص – 12 ظ)"
        case .afternoon: return "الظهيرة والعصر (12 ظ – 5 م)"
        case .evening:   return "المساء (5 م – 9 م)"
        case .night:     return "الليل (9 م – 5 ص)"
        }
    }

    static func from(hour: Int) -> HabitTimeWindow {
        switch hour {
        case 5..<12:  return .morning
        case 12..<17: return .afternoon
        case 17..<21: return .evening
        default:      return .night
        }
    }
}

/// الإعدادات الذكية الشاملة لكل عادة (محفوظة خارج SwiftData للحفاظ على توافق `AppSchemaV6`).
struct SmartHabitProfile: Codable, Equatable, Sendable {
    var executionMode: HabitExecutionMode = .simple
    var useOptionalFocusTimer: Bool = false
    var focusTargetMinutes: Int = 20
    var adhkarPeriod: AdhkarPeriod? = nil
    var bookConfig: BookHabitConfig = BookHabitConfig()
    var mediaConfig: MediaHabitConfig = MediaHabitConfig()
    /// إعدادات سلوكية اختيارية للمرحلة 1C-A (متوافقة رجعياً مع JSON القديم).
    var scheduleCadence: HabitScheduleCadence? = nil
    var weeklyTargetCount: Int? = nil
    var contextTag: String? = nil
    var preferredTimeWindow: HabitTimeWindow? = nil
}

/// سجل تفصيلي يومي للوقت المنقضي والكمية المنجزة (صفحات، فيديوهات، تكرار) لتغذية تقرير العادة.
struct DailyHabitSessionLog: Codable, Equatable, Sendable, Identifiable {
    var id: String { dayKey }
    var dayKey: String
    var durationSeconds: Int = 0
    var pagesRead: Int = 0
    var fromPage: Int? = nil
    var toPage: Int? = nil
    var mediaCount: Int = 0
    var repetitionCount: Int = 0
    var sessionCount: Int = 0
    var updatedAt: Date = .now

    var durationMinutes: Int {
        durationSeconds / 60
    }
}

/// سجل جلسة تنفيذ منفصلة (صباح/ظهر/مساء) مع إمكانية التعديل والحذف وإعادة احتساب المجموع اليومي.
struct HabitSessionRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var habitID: UUID
    var dayKey: String
    var startedAt: Date = .now
    var endedAt: Date = .now
    var durationSeconds: Int = 0
    var pagesRead: Int = 0
    var fromPage: Int? = nil
    var toPage: Int? = nil
    var mediaCount: Int = 0
    var repetitionCount: Int = 0
    var note: String = ""

    var durationMinutes: Int {
        durationSeconds / 60
    }
}

enum HabitSmartPersistence {
    private static let profilesKey = "personalos.habit.smartProfiles.v1"
    private static let sessionsKey = "personalos.habit.sessionLogs.v1"
    static let individualSessionsKey = "personalos.habit.individualSessions.v1"

    // MARK: - Smart Profiles

    static func loadAllProfiles(defaults: UserDefaults = .standard) -> [String: SmartHabitProfile] {
        guard let data = defaults.data(forKey: profilesKey),
              let decoded = try? JSONDecoder().decode([String: SmartHabitProfile].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAllProfiles(_ dict: [String: SmartHabitProfile], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        defaults.set(data, forKey: profilesKey)
    }

    static func profile(for habitID: UUID, defaults: UserDefaults = .standard) -> SmartHabitProfile {
        loadAllProfiles(defaults: defaults)[habitID.uuidString] ?? SmartHabitProfile()
    }

    static func setProfile(_ profile: SmartHabitProfile, for habitID: UUID, defaults: UserDefaults = .standard) {
        var all = loadAllProfiles(defaults: defaults)
        if profile == SmartHabitProfile() {
            all.removeValue(forKey: habitID.uuidString)
        } else {
            all[habitID.uuidString] = profile
        }
        saveAllProfiles(all, defaults: defaults)
    }

    static func updateProfile(
        for habitID: UUID,
        defaults: UserDefaults = .standard,
        transform: (inout SmartHabitProfile) -> Void
    ) {
        var current = profile(for: habitID, defaults: defaults)
        transform(&current)
        setProfile(current, for: habitID, defaults: defaults)
    }

    // MARK: - Daily Session Logs

    static func loadAllSessions(defaults: UserDefaults = .standard) -> [String: [String: DailyHabitSessionLog]] {
        guard let data = defaults.data(forKey: sessionsKey),
              let decoded = try? JSONDecoder().decode([String: [String: DailyHabitSessionLog]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAllSessions(_ dict: [String: [String: DailyHabitSessionLog]], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        defaults.set(data, forKey: sessionsKey)
    }

    static func sessions(for habitID: UUID, defaults: UserDefaults = .standard) -> [DailyHabitSessionLog] {
        let map = loadAllSessions(defaults: defaults)[habitID.uuidString] ?? [:]
        return map.values.sorted { $0.dayKey < $1.dayKey }
    }

    static func session(for habitID: UUID, on day: DayKey, defaults: UserDefaults = .standard) -> DailyHabitSessionLog {
        let map = loadAllSessions(defaults: defaults)[habitID.uuidString] ?? [:]
        return map[day.rawValue] ?? DailyHabitSessionLog(dayKey: day.rawValue)
    }

    static func recordSession(
        for habitID: UUID,
        on day: DayKey,
        addSeconds: Int = 0,
        addPages: Int = 0,
        fromPage: Int? = nil,
        toPage: Int? = nil,
        addMedia: Int = 0,
        addRepetitions: Int = 0,
        defaults: UserDefaults = .standard
    ) {
        var all = loadAllSessions(defaults: defaults)
        var habitMap = all[habitID.uuidString] ?? [:]
        var entry = habitMap[day.rawValue] ?? DailyHabitSessionLog(dayKey: day.rawValue)

        entry.durationSeconds = max(0, entry.durationSeconds + addSeconds)
        entry.pagesRead = max(0, entry.pagesRead + addPages)
        if let fromPage, entry.fromPage == nil { entry.fromPage = fromPage }
        if let toPage { entry.toPage = toPage }
        entry.mediaCount = max(0, entry.mediaCount + addMedia)
        entry.repetitionCount = max(0, entry.repetitionCount + addRepetitions)
        entry.sessionCount = max(1, entry.sessionCount + 1)
        entry.updatedAt = .now

        habitMap[day.rawValue] = entry
        all[habitID.uuidString] = habitMap
        saveAllSessions(all, defaults: defaults)
    }

    static func setTodayPages(
        _ pagesRead: Int,
        toPage: Int?,
        for habitID: UUID,
        on day: DayKey,
        defaults: UserDefaults = .standard
    ) {
        var all = loadAllSessions(defaults: defaults)
        var habitMap = all[habitID.uuidString] ?? [:]
        var entry = habitMap[day.rawValue] ?? DailyHabitSessionLog(dayKey: day.rawValue)
        entry.pagesRead = max(0, pagesRead)
        if let toPage { entry.toPage = toPage }
        entry.updatedAt = .now
        habitMap[day.rawValue] = entry
        all[habitID.uuidString] = habitMap
        saveAllSessions(all, defaults: defaults)
    }

    static func deleteData(for habitID: UUID, defaults: UserDefaults = .standard) {
        var profiles = loadAllProfiles(defaults: defaults)
        profiles.removeValue(forKey: habitID.uuidString)
        saveAllProfiles(profiles, defaults: defaults)

        var sessions = loadAllSessions(defaults: defaults)
        sessions.removeValue(forKey: habitID.uuidString)
        saveAllSessions(sessions, defaults: defaults)

        var allIndividual = loadAllIndividualSessions(defaults: defaults)
        allIndividual.removeAll { $0.habitID == habitID }
        saveAllIndividualSessions(allIndividual, defaults: defaults)
    }

    // MARK: - Individual Habit Sessions

    static func loadAllIndividualSessions(defaults: UserDefaults = .standard) -> [HabitSessionRecord] {
        guard let data = defaults.data(forKey: individualSessionsKey),
              let decoded = try? JSONDecoder().decode([HabitSessionRecord].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.startedAt > $1.startedAt }
    }

    static func saveAllIndividualSessions(_ records: [HabitSessionRecord], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: individualSessionsKey)
        }
    }

    static func individualSessions(for habitID: UUID, on day: DayKey? = nil, defaults: UserDefaults = .standard) -> [HabitSessionRecord] {
        loadAllIndividualSessions(defaults: defaults).filter { record in
            record.habitID == habitID && (day == nil || record.dayKey == day?.rawValue)
        }
    }

    static func addIndividualSession(_ record: HabitSessionRecord, defaults: UserDefaults = .standard) {
        var all = loadAllIndividualSessions(defaults: defaults)
        guard !all.contains(where: { $0.id == record.id }) else { return }
        all.insert(record, at: 0)
        saveAllIndividualSessions(all, defaults: defaults)
        recomputeDailyAggregate(for: record.habitID, dayKey: record.dayKey, defaults: defaults)
    }

    static func updateIndividualSession(_ record: HabitSessionRecord, defaults: UserDefaults = .standard) {
        var all = loadAllIndividualSessions(defaults: defaults)
        if let idx = all.firstIndex(where: { $0.id == record.id }) {
            all[idx] = record
            saveAllIndividualSessions(all, defaults: defaults)
            recomputeDailyAggregate(for: record.habitID, dayKey: record.dayKey, defaults: defaults)
        }
    }

    static func deleteIndividualSession(id: UUID, habitID: UUID, dayKey: String, defaults: UserDefaults = .standard) {
        var all = loadAllIndividualSessions(defaults: defaults)
        all.removeAll { $0.id == id }
        saveAllIndividualSessions(all, defaults: defaults)
        recomputeDailyAggregate(for: habitID, dayKey: dayKey, defaults: defaults)
    }

    private static func recomputeDailyAggregate(for habitID: UUID, dayKey: String, defaults: UserDefaults) {
        let dayRecords = loadAllIndividualSessions(defaults: defaults)
            .filter { $0.habitID == habitID && $0.dayKey == dayKey }
        var all = loadAllSessions(defaults: defaults)
        var habitMap = all[habitID.uuidString] ?? [:]
        if dayRecords.isEmpty {
            habitMap.removeValue(forKey: dayKey)
        } else {
            var entry = habitMap[dayKey] ?? DailyHabitSessionLog(dayKey: dayKey)
            entry.durationSeconds = dayRecords.reduce(0) { $0 + max(0, $1.durationSeconds) }
            entry.pagesRead = dayRecords.reduce(0) { $0 + max(0, $1.pagesRead) }
            entry.mediaCount = dayRecords.reduce(0) { $0 + max(0, $1.mediaCount) }
            entry.repetitionCount = dayRecords.reduce(0) { $0 + max(0, $1.repetitionCount) }
            entry.fromPage = dayRecords.compactMap(\.fromPage).min()
            entry.toPage = dayRecords.compactMap(\.toPage).max()
            entry.sessionCount = dayRecords.count
            entry.updatedAt = .now
            habitMap[dayKey] = entry
        }
        all[habitID.uuidString] = habitMap
        saveAllSessions(all, defaults: defaults)
    }
}
