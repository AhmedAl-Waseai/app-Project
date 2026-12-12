import Foundation

/// الأسباب النفسية والشعورية خلف الرغبة أو الزلّة (مستلهم من كتاب "ممتلئ بالفراغ" - د. عماد رشاد عثمان).
enum EmotionalTrigger: String, CaseIterable, Identifiable, Codable, Sendable {
    case boredom = "boredom"
    case loneliness = "loneliness"
    case anxiety = "anxiety"
    case exhaustion = "exhaustion"
    case anger = "anger"
    case habitCue = "habit_cue"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .boredom:    return "ملل وفراغ"
        case .loneliness: return "وحدة أو غربة"
        case .anxiety:    return "قلق وتوتر"
        case .exhaustion: return "إرهاق وتعب"
        case .anger:      return "غضب أو إحباط"
        case .habitCue:   return "محفّز بيئي معتاد"
        }
    }

    var systemImage: String {
        switch self {
        case .boredom:    return "hourglass"
        case .loneliness: return "person.fill.questionmark"
        case .anxiety:    return "waveform.path.ecg"
        case .exhaustion: return "battery.25percent"
        case .anger:      return "flame"
        case .habitCue:   return "mappin.and.ellipse"
        }
    }

    var suggestedHealthyNeed: String {
        switch self {
        case .boredom:    return "تحتاج تحفيزاً صحياً: مشي سريع 10 دقائق أو نشاط يدوي."
        case .loneliness: return "تحتاج تواصلاً حقيقياً: تواصل مع صديق أو قريب الآن."
        case .anxiety:    return "تحتاج تهدئة الجهاز العصبي: تنفس عميق 4-7-8 ووضوء."
        case .exhaustion: return "تحتاج راحة حقيقية لا مهرباً: قيلولة 20 دقيقة أو نوم مبكر."
        case .anger:      return "تحتاج تفريغاً آمناً: اكتب ما يضايقك أو تحرك بدنياً."
        case .habitCue:   return "غيّر المكان فوراً وضع الهاتف في غرفة أخرى."
        }
    }
}

/// مراجعة أسبوعية للتعافي وفهم الأنماط دون لوم.
struct RecoveryWeeklyReview: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var weekKey: String
    var createdAt: Date = .now
    var whatHelped: String = ""
    var hardestMoment: String = ""
    var nextWeekAdjustment: String = ""
}

/// إعدادات خصوصية بيانات التعافي.
struct RecoveryPrivacySettings: Codable, Equatable, Sendable {
    var hideDetailsOnLockScreen: Bool = true
    var excludeFromPublicActivityFeed: Bool = true
    var includeInBackup: Bool = false
    var disableDetailedNotes: Bool = false
}

/// ملف التعافي الشخصي لعادة ضارة (يدمج مفاهيم العادات الذرية وممتلئ بالفراغ).
struct BadHabitRecoveryProfile: Codable, Equatable, Sendable {
    var behaviorGoal: String = "استبدال العادة بسلوك هادئ وواعٍ"
    var newIdentity: String = "أنا شخص حرّ ومسيطر على اختياراته"
    var costReasons: [String] = [
        "تستنزف وقتي وصفاء ذهني",
        "تُضعف ثقتي بنفسي بعد انتهائها"
    ]
    var triggers: [String] = [
        "البقاء وحيداً مع الهاتف ليلاً",
        "التصفح العشوائي عند التعب"
    ]
    var healthyAlternatives: [String] = [
        "الوضوء وصلاة ركعتين",
        "الخروج من الغرفة والمشي 10 دقائق",
        "شرب كوب ماء بارد والتنفس العميق"
    ]
    var environmentChanges: [String] = [
        "ترك الهاتف خارج غرفة النوم ليلاً",
        "تفعيل فلتر المحتوى وإغلاق الإشعارات المشتتة"
    ]
    var copingPlans: [String] = [
        "إذا شعرت بالملل ليلاً، سأغلق الشاشة وأمشي 5 دقائق"
    ]
    var weeklyReviews: [RecoveryWeeklyReview] = []
    var sosDurationSeconds: Int = 300
}

struct BadHabitRecoveryEvent: Identifiable, Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case cravingLogged
        case urgeResisted
        case slipLogged

        var title: String {
            switch self {
            case .cravingLogged: return "تسجيل رغبة"
            case .urgeResisted:  return "مقاومة رغبة"
            case .slipLogged:    return "تسجيل انتكاسة"
            }
        }
    }

    var id: UUID = UUID()
    var dayKey: String
    var timestamp: Date = .now
    var kind: Kind
    var trigger: EmotionalTrigger? = nil
    var urgeIntensity: Int? = nil // 1..10
    var locationContext: String? = nil
    var timeOfDayLabel: String? = nil
    var alternativeUsed: String? = nil
    var note: String = ""
}

/// تخزين وتحليل بيانات التعافي للعادة السلبية (`.negative` / `.recovery`).
enum BadHabitRecoveryPersistence {
    static let profilesKey = "personalos.recovery.profiles.v1"
    static let eventsKey = "personalos.recovery.events.v1"
    static let privacyKey = "personalos.recovery.privacy.v1"

    static func privacySettings(defaults: UserDefaults = .standard) -> RecoveryPrivacySettings {
        guard let data = defaults.data(forKey: privacyKey),
              let decoded = try? JSONDecoder().decode(RecoveryPrivacySettings.self, from: data) else {
            return RecoveryPrivacySettings()
        }
        return decoded
    }

    static func savePrivacySettings(_ settings: RecoveryPrivacySettings, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: privacyKey)
        }
    }

    static func loadAllProfiles(defaults: UserDefaults = .standard) -> [String: BadHabitRecoveryProfile] {
        guard let data = defaults.data(forKey: profilesKey),
              let decoded = try? JSONDecoder().decode([String: BadHabitRecoveryProfile].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAllProfiles(_ dict: [String: BadHabitRecoveryProfile], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(dict) {
            defaults.set(data, forKey: profilesKey)
        }
    }

    static func profile(for habitID: UUID, defaults: UserDefaults = .standard) -> BadHabitRecoveryProfile {
        loadAllProfiles(defaults: defaults)[habitID.uuidString] ?? BadHabitRecoveryProfile()
    }

    static func saveProfile(_ profile: BadHabitRecoveryProfile, for habitID: UUID, defaults: UserDefaults = .standard) {
        var dict = loadAllProfiles(defaults: defaults)
        dict[habitID.uuidString] = profile
        saveAllProfiles(dict, defaults: defaults)
    }

    static func loadAllEvents(defaults: UserDefaults = .standard) -> [String: [BadHabitRecoveryEvent]] {
        guard let data = defaults.data(forKey: eventsKey),
              let decoded = try? JSONDecoder().decode([String: [BadHabitRecoveryEvent]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAllEvents(_ dict: [String: [BadHabitRecoveryEvent]], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(dict) {
            defaults.set(data, forKey: eventsKey)
        }
    }

    static func events(for habitID: UUID, defaults: UserDefaults = .standard) -> [BadHabitRecoveryEvent] {
        (loadAllEvents(defaults: defaults)[habitID.uuidString] ?? []).sorted { $0.timestamp > $1.timestamp }
    }

    static func logEvent(_ event: BadHabitRecoveryEvent, for habitID: UUID, defaults: UserDefaults = .standard) {
        let privacy = privacySettings(defaults: defaults)
        var sanitized = event
        if privacy.disableDetailedNotes {
            sanitized.note = ""
            sanitized.locationContext = nil
        }

        var dict = loadAllEvents(defaults: defaults)
        var list = dict[habitID.uuidString] ?? []
        if !list.contains(where: { $0.id == sanitized.id }) {
            list.append(sanitized)
            dict[habitID.uuidString] = list
            saveAllEvents(dict, defaults: defaults)
        }
    }

    /// حساب نسبة الصمود دون تصفير قاسٍ يدمّر الدافعية.
    static func recoveryStats(
        for habit: Habit,
        daysWindow: Int = 30,
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> (cleanDays: Int, totalDays: Int, rate: Double, urgesResisted: Int, topTrigger: EmotionalTrigger?) {
        let eventsList = events(for: habit.id, defaults: defaults)
        let slipDays = Set(eventsList.filter { $0.kind == .slipLogged }.map(\.dayKey))
        let urgesResisted = eventsList.filter { $0.kind == .urgeResisted }.count

        var validDays = 0
        var cleanDays = 0
        for offset in 0..<daysWindow {
            let d = today.adding(days: -offset)
            guard habit.existed(on: d) else { continue }
            validDays += 1
            if !slipDays.contains(d.rawValue) {
                cleanDays += 1
            }
        }

        let rate = validDays > 0 ? Double(cleanDays) / Double(validDays) : 1.0
        var triggerCounts: [EmotionalTrigger: Int] = [:]
        for event in eventsList {
            if let trig = event.trigger {
                triggerCounts[trig, default: 0] += 1
            }
        }
        let topTrigger = triggerCounts.max(by: { $0.value < $1.value })?.key
        return (cleanDays, max(validDays, 1), rate, urgesResisted, topTrigger)
    }

    /// البدائل الصحية الأكثر نجاحاً مع الرغبات المقاومة.
    static func effectiveAlternatives(for habitID: UUID, defaults: UserDefaults = .standard) -> [(alternative: String, count: Int)] {
        let resisted = events(for: habitID, defaults: defaults).filter { $0.kind == .urgeResisted }
        var counts: [String: Int] = [:]
        for ev in resisted {
            if let alt = ev.alternativeUsed, !alt.isEmpty {
                counts[alt, default: 0] += 1
            }
        }
        return counts.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
    }

    static func deleteData(for habitID: UUID, defaults: UserDefaults = .standard) {
        var profiles = loadAllProfiles(defaults: defaults)
        profiles.removeValue(forKey: habitID.uuidString)
        saveAllProfiles(profiles, defaults: defaults)

        var events = loadAllEvents(defaults: defaults)
        events.removeValue(forKey: habitID.uuidString)
        saveAllEvents(events, defaults: defaults)
    }
}
