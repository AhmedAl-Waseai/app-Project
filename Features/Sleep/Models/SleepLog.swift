import Foundation
import SwiftData

/// مصدر سجل النوم: يدوي أو مستورد من Apple Health.
nonisolated enum SleepSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case manual
    case appleHealth

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .manual:      return isEnglish ? "Manual" : "يدوي"
        case .appleHealth: return "Apple Health"
        }
    }

    var systemImage: String {
        switch self {
        case .manual:      return "square.and.pencil"
        case .appleHealth: return "heart.fill"
        }
    }
}

/// مراحل النوم المستوردة من Apple Health فقط (لا تُفترض ولا تُخترع للسجلات اليدوية).
nonisolated enum SleepStageKind: String, Codable, CaseIterable, Sendable {
    case inBed
    case asleepUnspecified
    case asleepCore
    case asleepDeep
    case asleepREM
    case awake

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .inBed:             return isEnglish ? "In Bed" : "في السرير"
        case .asleepUnspecified: return isEnglish ? "Asleep" : "نوم"
        case .asleepCore:        return isEnglish ? "Core" : "نوم أساسي"
        case .asleepDeep:        return isEnglish ? "Deep" : "نوم عميق"
        case .asleepREM:         return isEnglish ? "REM" : "نوم الأحلام (REM)"
        case .awake:             return isEnglish ? "Awake" : "استيقاظ"
        }
    }
}

/// ملخص مدة مرحلة نوم واحدة بالدقائق (يُحفظ فقط إذا توفرت بيانات مراحل حقيقية من HealthKit).
nonisolated struct SleepStageSummary: Codable, Equatable, Identifiable, Sendable {
    var id: String { stage.rawValue }
    var stage: SleepStageKind
    var minutes: Int
}

/// استيقاظ مؤقت أثناء الليل (يدوي أو مستورد من HealthKit).
nonisolated struct SleepInterruption: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var startTime: Date
    var endTime: Date
    var note: String = ""

    var durationMinutes: Int {
        max(0, Int((endTime.timeIntervalSince(startTime) / 60.0).rounded()))
    }
}

/// سجل نوم ليلي واحد في Personal OS.
///
/// يعتمد `dayKey` على يوم الاستيقاظ المنطقي (`yyyy-MM-dd`) حتى لا ينزاح السجل
/// عند النوم بعد منتصف الليل أو عند تغيير المنطقة الزمنية.
@Model
final class SleepLog {
    var id: UUID = UUID()
    /// يوم الاستيقاظ المنطقي بصيغة `yyyy-MM-dd`.
    var dayKey: String = ""
    /// لحظة بداية النوم الفعلية (UTC Date).
    var bedtime: Date = Date.now
    /// لحظة الاستيقاظ الفعلية (UTC Date).
    var wakeTime: Date = Date.now
    /// صافي مدة النوم بالدقائق بعد خصم فترات الاستيقاظ المسجلة.
    var durationMinutes: Int = 0
    /// تقييم جودة النوم اليدوي (1 إلى 5) — اختياري.
    var qualityRating: Int? = nil
    /// ملاحظات المستخدم حول النوم.
    var notes: String = ""
    /// مصدر السجل (`manual` أو `appleHealth`).
    var sourceRaw: String = SleepSource.manual.rawValue
    /// اسم الجهاز أو التطبيق المصدر عند الاستيقاظ (مثلاً Apple Watch / iPhone).
    var externalSourceName: String = ""
    /// معرّف فريد لعينة/جلسة HealthKit لمنع التكرار عند المزامنة.
    var healthKitUUID: String? = nil
    /// بيانات فترات الاستيقاظ أثناء الليل بصيغة JSON.
    var interruptionsData: Data? = nil
    /// بيانات مراحل النوم إن توفرت من Apple Health فقط بصيغة JSON.
    var stagesSummaryData: Data? = nil
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(
        id: UUID = UUID(),
        dayKey: String,
        bedtime: Date,
        wakeTime: Date,
        durationMinutes: Int,
        qualityRating: Int? = nil,
        notes: String = "",
        source: SleepSource = .manual,
        externalSourceName: String = "",
        healthKitUUID: String? = nil,
        interruptions: [SleepInterruption] = [],
        stagesSummary: [SleepStageSummary]? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.dayKey = dayKey
        self.bedtime = bedtime
        self.wakeTime = wakeTime
        self.durationMinutes = durationMinutes
        self.qualityRating = qualityRating
        self.notes = notes
        self.sourceRaw = source.rawValue
        self.externalSourceName = externalSourceName
        self.healthKitUUID = healthKitUUID
        self.interruptionsData = interruptions.isEmpty ? nil : (try? JSONEncoder().encode(interruptions))
        self.stagesSummaryData = stagesSummary.flatMap { $0.isEmpty ? nil : (try? JSONEncoder().encode($0)) }
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var source: SleepSource {
        get { SleepSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var day: DayKey? {
        DayKey(rawValue: dayKey)
    }

    var interruptions: [SleepInterruption] {
        get {
            guard let interruptionsData,
                  let decoded = try? JSONDecoder().decode([SleepInterruption].self, from: interruptionsData) else {
                return []
            }
            return decoded.sorted { $0.startTime < $1.startTime }
        }
        set {
            interruptionsData = newValue.isEmpty ? nil : (try? JSONEncoder().encode(newValue))
        }
    }

    var stagesSummary: [SleepStageSummary]? {
        get {
            guard let stagesSummaryData,
                  let decoded = try? JSONDecoder().decode([SleepStageSummary].self, from: stagesSummaryData) else {
                return nil
            }
            return decoded.isEmpty ? nil : decoded
        }
        set {
            stagesSummaryData = newValue.flatMap { $0.isEmpty ? nil : (try? JSONEncoder().encode($0)) }
        }
    }

    var totalInterruptionMinutes: Int {
        interruptions.reduce(0) { $0 + $1.durationMinutes }
    }

    var timeInBedMinutes: Int {
        max(0, Int((wakeTime.timeIntervalSince(bedtime) / 60.0).rounded()))
    }
}
