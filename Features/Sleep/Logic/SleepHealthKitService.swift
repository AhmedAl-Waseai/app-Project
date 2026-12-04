import Foundation
#if canImport(HealthKit)
import HealthKit
#endif

/// جلسة نوم مجمّعة مستوردة من Apple Health.
nonisolated struct HealthKitSleepSession: Equatable, Sendable {
    let sessionKey: String
    let bedtime: Date
    let wakeTime: Date
    let netSleepMinutes: Int
    let sourceName: String
    let interruptions: [SleepInterruption]
    let stagesSummary: [SleepStageSummary]?
}

/// حالة توفر وصلاحية Apple Health على الجهاز الحالي.
nonisolated enum HealthKitAvailability: Equatable, Sendable {
    case available
    case unavailableDevice(reason: String)
    case missingConfiguration(reason: String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }
}

/// تكامل آمن مع HealthKit لقراءة بيانات النوم المتاحة فقط.
///
/// - لا يفترض توفر HealthKit على macOS أو جميع الأجهزة.
/// - يتحقق من وجود `NSHealthShareUsageDescription` قبل طلب الصلاحية.
/// - لا يرسل أي بيانات خارجية ولا يخترع مراحل نوم غير موجودة.
@MainActor
enum SleepHealthKitService {

    static func availability() -> HealthKitAvailability {
        let isEnglish = AppLanguage.current() == .english
        #if os(iOS) && canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable() else {
            return .unavailableDevice(
                reason: isEnglish
                    ? "Apple Health is not available on this device. You can log sleep manually."
                    : "خدمة Apple Health غير متاحة على هذا الجهاز. يمكنك تسجيل النوم يدوياً دائماً."
            )
        }
        guard Bundle.main.object(forInfoDictionaryKey: "NSHealthShareUsageDescription") != nil else {
            return .missingConfiguration(
                reason: isEnglish
                    ? "HealthKit permission description is not configured yet."
                    : "لم يتم تفعيل وصف صلاحية HealthKit في إعدادات التطبيق بعد."
            )
        }
        return .available
        #else
        return .unavailableDevice(
            reason: isEnglish
                ? "Apple Health sleep import is available on iPhone. On Mac, use manual logging or sync via backup."
                : "استيراد Apple Health متاح على iPhone. على Mac يمكنك التسجيل يدوياً أو المزامنة عبر النسخ الاحتياطي."
        )
        #endif
    }

    static func requestReadAuthorization() async throws -> Bool {
        guard availability().isAvailable else { return false }
        #if os(iOS) && canImport(HealthKit)
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return false
        }
        let store = HKHealthStore()
        try await store.requestAuthorization(toShare: [], read: [sleepType])
        return true
        #else
        return false
        #endif
    }

    /// يقرأ عينات النوم من Apple Health خلال آخر `days` يوماً ويجمعها في جلسات ليلية نظيفة.
    static func fetchSleepSessions(days: Int = 30, now: Date = .now) async throws -> [HealthKitSleepSession] {
        guard availability().isAvailable else { return [] }
        #if os(iOS) && canImport(HealthKit)
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return []
        }
        let store = HKHealthStore()
        let startDate = Calendar.gregorian().date(byAdding: .day, value: -days, to: now) ?? now
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: now, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        let samples: [HKCategorySample] = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sort]
            ) { _, results, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: (results as? [HKCategorySample]) ?? [])
                }
            }
            store.execute(query)
        }

        return groupSamplesIntoSessions(samples)
        #else
        return []
        #endif
    }

    #if os(iOS) && canImport(HealthKit)
    private static func groupSamplesIntoSessions(_ samples: [HKCategorySample]) -> [HealthKitSleepSession] {
        guard !samples.isEmpty else { return [] }

        // تجميع العينات المتقاربة (فجوة <= 90 دقيقة) في جلسة نوم ليلية واحدة.
        let sorted = samples.sorted { $0.startDate < $1.startDate }
        var groups: [[HKCategorySample]] = []
        let maxGapSeconds: TimeInterval = 90 * 60

        for sample in sorted {
            if let lastGroup = groups.last,
               let lastEnd = lastGroup.map(\.endDate).max(),
               sample.startDate.timeIntervalSince(lastEnd) <= maxGapSeconds {
                groups[groups.count - 1].append(sample)
            } else {
                groups.append([sample])
            }
        }

        return groups.compactMap { group -> HealthKitSleepSession? in
            guard let firstStart = group.map(\.startDate).min(),
                  let lastEnd = group.map(\.endDate).max(),
                  lastEnd > firstStart else { return nil }

            var stageMinutes: [SleepStageKind: Int] = [:]
            var awakeInterruptions: [SleepInterruption] = []
            var asleepMinutesTotal = 0
            var hasSpecificStages = false

            for sample in group {
                let kind = mapCategoryValue(sample.value)
                let mins = max(0, Int((sample.endDate.timeIntervalSince(sample.startDate) / 60.0).rounded()))
                stageMinutes[kind, default: 0] += mins

                switch kind {
                case .asleepCore, .asleepDeep, .asleepREM:
                    hasSpecificStages = true
                    asleepMinutesTotal += mins
                case .asleepUnspecified:
                    asleepMinutesTotal += mins
                case .awake:
                    if mins > 0 {
                        awakeInterruptions.append(
                            SleepInterruption(startTime: sample.startDate, endTime: sample.endDate, note: "")
                        )
                    }
                case .inBed:
                    break
                }
            }

            // إذا توفرت عينات "في السرير" فقط دون أي عينة نوم، نستخدم وقت السرير كمدة أساسية دون ادعاء مراحل.
            let grossMinutes = Int((lastEnd.timeIntervalSince(firstStart) / 60.0).rounded())
            let netMinutes = asleepMinutesTotal > 0 ? asleepMinutesTotal : grossMinutes
            guard netMinutes >= SleepCalculationService.minimumDurationMinutes else { return nil }

            let stages: [SleepStageSummary]? = hasSpecificStages
                ? SleepStageKind.allCases.compactMap { kind in
                    guard let mins = stageMinutes[kind], mins > 0 else { return nil }
                    return SleepStageSummary(stage: kind, minutes: mins)
                }
                : nil

            let primarySource = group
                .map { $0.sourceRevision.source.name }
                .first(where: { !$0.isEmpty }) ?? "Apple Health"

            let sessionKey = "hk-\(Int(firstStart.timeIntervalSince1970))-\(Int(lastEnd.timeIntervalSince1970))"

            return HealthKitSleepSession(
                sessionKey: sessionKey,
                bedtime: firstStart,
                wakeTime: lastEnd,
                netSleepMinutes: netMinutes,
                sourceName: primarySource,
                interruptions: awakeInterruptions,
                stagesSummary: stages
            )
        }
    }

    private static func mapCategoryValue(_ value: Int) -> SleepStageKind {
        if #available(iOS 16.0, *) {
            switch HKCategoryValueSleepAnalysis(rawValue: value) {
            case .inBed:             return .inBed
            case .asleepUnspecified: return .asleepUnspecified
            case .awake:             return .awake
            case .asleepCore:        return .asleepCore
            case .asleepDeep:        return .asleepDeep
            case .asleepREM:         return .asleepREM
            default:                 return .asleepUnspecified
            }
        } else {
            switch value {
            case HKCategoryValueSleepAnalysis.inBed.rawValue: return .inBed
            case HKCategoryValueSleepAnalysis.awake.rawValue: return .awake
            default: return .asleepUnspecified
            }
        }
    }
    #endif
}
