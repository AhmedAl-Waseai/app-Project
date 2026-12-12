import Foundation

/// مستوى ثقة المحلل في التصنيف المقترح.
nonisolated enum CaptureConfidence: String, Equatable, Sendable {
    case high
    case medium
    case low
}

/// نوع الإدخال الملتقط (مستقل عن طبقة العرض لتسهيل الاختبار).
nonisolated enum CaptureKind: String, CaseIterable, Equatable, Sendable {
    case task
    case habit
    case finance
    case sleep
    case goal
}

/// مرشح مطابقة لعادة حالية لتسجيل جلسة/تقدم بدلاً من إنشاء عادة مكررة.
nonisolated struct HabitMatchCandidate: Equatable, Sendable {
    var habitID: UUID
    var habitName: String
    var unit: String
    var isDuration: Bool
    var isCounted: Bool
    var score: Int
}

/// عنصر مفرد مستخرج من نص الإضافة السريعة.
nonisolated struct CaptureParseResult: Equatable, Sendable {
    var rawText: String
    var kind: CaptureKind
    var confidence: CaptureConfidence
    var alternativeKinds: [CaptureKind]

    /// العنوان النظيف بعد إزالة الكلمات الدلالية والوقت والمبلغ.
    var cleanTitle: String

    // حقول مشتركة للتاريخ
    var dayOffset: Int?
    var weekday: Int?

    // حقول المهام
    var timeMinutes: Int?
    var timeLabel: String?
    var priorityRaw: Int?
    var estimatedMinutes: Int?

    // حقول العادات
    var habitKindRaw: Int?
    var habitTarget: Int?
    var habitUnit: String
    var habitCue: String?
    var habitWeekdays: [Int]?

    // حقول المالية
    var amount: Double?
    var isIncome: Bool
    var isTransfer: Bool

    // حقول النوم
    var sleepDurationMinutes: Int?
    var sleepBedHour: Int?
    var sleepBedMinute: Int?
    var sleepWakeHour: Int?
    var sleepWakeMinute: Int?
    var sleepTimeIsAmbiguous: Bool

    // حقول الأهداف
    var goalDeadlineKindRaw: Int?
    var goalMonths: Int?

    /// عناصر متعددة عند فصل نص مثل «خبز 500 وبنزين 3000».
    var multiItems: [CaptureParseResult]
}

/// محلل الإدخال السريع الذكي الموحد (حتمي، محلي، يدعم العربية الفصحى واللهجة اليمنية والإنجليزية).
///
/// يعتمد على:
/// - مطابقة الكلمات الكاملة (مع تجريد السوابق `ال`، `و`، `ب`، `ل` للكلمات الطويلة فقط).
/// - نظام نقاط (Scoring) بدل أولوية if/else العمياء.
/// - اشتراط إشارة ثانية للكلمات الملتبسة (`مشروع`، `عميل`، `استلام`، `تحويل`، `بيع`).
/// - تجاهل الأرقام المتبوعة بوحدات كمية أو زمنية عند استخراج المبلغ المالي.
/// - احترام التحديد اليدوي للنوع (`forcedKind`) دون إعادة تغييره عند تعديل النص.
nonisolated enum CaptureParser {

    // MARK: - الكلمات المفتاحية ونظام النقاط

    private static let strongIncomeWords: Set<String> = [
        "راتب", "رواتب", "معاش", "مكافاه", "مكافآت", "حافز", "عموله", "بونص",
        "دخل", "مدخول", "ايراد", "ارباح", "ربح", "عائد", "ايداع", "استرداد", "مرتجع",
        "تعويض", "عيديه", "منحه", "يوميتي", "قبضت", "استلمت", "وصلني",
        "salary", "salaries", "paycheck", "income", "bonus", "commission",
        "revenue", "profit", "dividend", "refund", "cashback", "deposit", "payout"
    ]

    private static let strongExpenseWords: Set<String> = [
        "اشتريت", "شريت", "صرفت", "صرف", "دفعت", "مصروف", "مشتريات", "فاتوره",
        "بنزين", "بترول", "ديزل", "غاز", "خبز", "روتي", "بقاله", "سوبرماركت",
        "مطعم", "كافيه", "مقهى", "قهوه", "شاي", "فطور", "صبوح", "غداء", "غدا", "عشاء", "عشا",
        "ايجار", "قسط", "اقساط", "كهرباء", "انترنت", "واي فاي", "رصيد", "شحن",
        "صيدليه", "دواء", "علاج", "تاكسي", "اوبر", "كريم", "باص", "تذكره",
        "اشتراك", "نتفلكس", "سبوتيفاي", "رسوم", "ضريبه", "سداد", "سددت", "مواصلات",
        "bought", "spent", "paid", "expense", "petrol", "fuel", "grocery", "groceries",
        "restaurant", "coffee", "rent", "bill", "bills", "pharmacy", "uber", "taxi", "subscription", "transport"
    ]

    private static let expenseNounHints: Set<String> = [
        "سكر", "رز", "دقيق", "زيت", "حليب", "لبن", "جبن", "بيض", "لحم", "دجاج", "سمك",
        "خضار", "فواكه", "طماط", "بطاط", "بصل", "ماء", "مويه", "عصير", "حلا", "كيك",
        "بيتزا", "برجر", "شاورما", "بروست", "مندي", "كبسه", "سلته", "فحسه",
        "ملابس", "ثوب", "شماغ", "عبايه", "حذاء", "جزمه", "شنطه", "عطر", "ساعه",
        "جوال", "شاحن", "كابل", "سماعه", "صيانه", "تصليح", "غسيل", "قات", "هديه", "هدايا"
    ]

    /// كلمات ملتبسة لا تكفي وحدها لتحديد النوع المالي — تتطلب إشارة ثانية (مبلغ، عملة، أو فعل مالي).
    private static let ambiguousFinanceWords: Set<String> = [
        "مشروع", "عميل", "زبون", "استلام", "تحويل", "حواله", "بيع", "بعت",
        "شغل", "عمل", "فريلانس", "متجر", "تصفية", "سلفه", "قرض", "حلاق", "مغسله",
        "project", "client", "transfer", "freelance", "sale", "sales", "barber"
    ]

    private static let transferWords: Set<String> = [
        "تحويل", "حولت", "حواله", "نقل", "transfer"
    ]

    private static let currencyTokens: Set<String> = [
        "ريال", "ريالات", "رس", "ر.س", "دولار", "يورو", "درهم", "دينار", "جنيه",
        "يمني", "سعودي", "مصري", "usd", "sar", "yer", "aed", "eur", "$"
    ]

    private static let sleepWords: Set<String> = [
        "نوم", "نمت", "انام", "ينام", "تنام", "رقدت", "ارقد", "رقاد", "غفيت", "غفوه",
        "قيلوله", "سهرت", "سهران", "ارق", "استيقظت", "استيقاظ", "صحيت", "صحوة", "فقت",
        "فراش", "وساده", "مخده", "نعاس", "نعسان",
        "sleep", "slept", "sleeping", "nap", "bedtime", "wake", "woke", "insomnia", "snooze"
    ]

    private static let habitWords: Set<String> = [
        "عاده", "عادات", "روتين", "اذكار", "تسبيح", "استغفار", "تهليل", "تكبير",
        "صلاه", "فجر", "وتر", "ضحى", "قيام", "تهجد", "قران", "تلاوه", "ورد",
        "قراءه", "اقرا", "تامل", "يوغا", "يوجا", "رياضه", "تمرين", "تمارين", "جيم",
        "مشي", "جري", "ركض", "سباحه", "اطاله", "تدوين", "يوميات", "امتنان",
        "صيام", "فيتامينات", "مكملات", "دش بارد", "بدون سكر", "تفريش", "شرب ماء",
        "habit", "habits", "routine", "adhkar", "quran", "meditation", "yoga",
        "workout", "gym", "exercise", "cardio", "hydrate", "fasting", "journaling"
    ]

    private static let goalWords: Set<String> = [
        "هدف", "اهداف", "احقق", "تحقيق", "انجاز", "تاسيس", "اطلاق", "تدشين",
        "تخرج", "دبلوم", "ماجستير", "دكتوراه", "بكالوريوس", "ادخار", "توفير", "استثمار",
        "حريه ماليه", "ماراثون", "ختم القران", "حفظ القران", "اتقان", "احتراف", "انهاء",
        "goal", "goals", "target", "milestone", "objective", "achieve", "savings", "invest", "marathon", "finish"
    ]

    private static let taskWords: Set<String> = [
        "مهمه", "مهام", "اتصال", "اتصل", "مكالمه", "تواصل", "اكلم", "رساله", "واتساب",
        "ايميل", "بريد", "اجتماع", "لقاء", "ميتنج", "موعد", "مقابله", "زياره", "ازور",
        "تسليم", "اسلم", "ارسال", "ارسل", "رفع", "تقديم", "طلب", "توصيل", "تجهيز",
        "تحضير", "اعداد", "ترتيب", "تنظيم", "تصليح", "فحص", "اختبار", "طباعه", "توقيع",
        "مراجعه", "اراجع", "تدقيق", "تعديل", "تحديث", "تجديد", "حجز", "رخصه", "جواز",
        "معامله", "واجب", "تكليف", "تقرير", "عرض", "برزنتيشن", "استلام",
        "task", "todo", "call", "email", "message", "meeting", "appointment", "visit",
        "submit", "send", "deliver", "prepare", "review", "update", "renew", "book", "report"
    ]

    /// وحدات الكمية والزمن التي تمنع اعتبار الرقم السابق لها مبلغاً مالياً.
    private static let quantityAndTimeUnits: Set<String> = [
        "كيلو", "كجم", "كيلوجرام", "جرام", "غرام", "حبه", "حبات", "علبه", "علب", "كيس", "اكياس",
        "لتر", "لترين", "ليتر", "مل", "متر", "سم", "قطعه", "قطع", "كرتون", "شدة", "ربطه",
        "دقيقه", "دقائق", "دقايق", "دق", "ساعه", "ساعات", "ساعتين",
        "يوم", "ايام", "اسبوع", "اسابيع", "شهر", "اشهر", "شهور", "شهرين", "سنه", "سنوات",
        "صفحه", "صفحات", "كوب", "اكواب", "مره", "مرات", "خطوه", "خطوات", "ركعه", "ركعات",
        "ايه", "ايات", "سوره", "سور", "جزء", "اجزاء", "حلقه", "حلقات", "تمرين", "تمارين",
        "فيديو", "فيديوهات", "درس", "دروس",
        "kg", "g", "mg", "l", "ml", "pcs", "pc", "min", "mins", "minute", "minutes",
        "hr", "hrs", "hour", "hours", "day", "days", "week", "weeks", "month", "months",
        "page", "pages", "lesson", "lessons", "video", "videos"
    ]

    // MARK: - نقطة الدخول الرئيسية

    static func parse(
        _ raw: String,
        defaultKind: CaptureKind = .task,
        forcedKind: CaptureKind? = nil
    ) -> CaptureParseResult? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // عند فرض نوع يدوي، نحترم اختيار المستخدم ولا نفصل كعناصر متعددة إلا في الوضع التلقائي أو عند وضوح الفواصل
        if forcedKind == nil {
            let multi = detectMultiItems(from: trimmed, defaultKind: defaultKind)
            if multi.count >= 2, var first = multi.first {
                first.multiItems = multi
                return first
            }
        }

        return parseSingle(trimmed, defaultKind: defaultKind, forcedKind: forcedKind)
    }

    // MARK: - مطابقة العادات الحالية (فصل إنشاء عادة vs تسجيل جلسة)

    static func matchExistingHabit(
        for rawText: String,
        cleanTitle: String,
        habits: [(id: UUID, name: String, unit: String, isDuration: Bool, isCounted: Bool)]
    ) -> HabitMatchCandidate? {
        let normRaw = SmartText.normalize(rawText)
        let normClean = SmartText.normalize(cleanTitle)
        guard !normRaw.isEmpty else { return nil }

        let rawTokens = Set(SmartText.tokens(normRaw))
        let cleanTokens = Set(SmartText.tokens(normClean))

        var best: HabitMatchCandidate?
        for habit in habits {
            let normHabit = SmartText.normalize(habit.name)
            guard !normHabit.isEmpty else { continue }

            var score = 0
            if normClean == normHabit || normRaw == normHabit {
                score = 100
            } else if !normClean.isEmpty && (normHabit.contains(normClean) || normClean.contains(normHabit)) {
                score = 75
            } else if normRaw.contains(normHabit) && normHabit.count >= 3 {
                score = 65
            } else {
                let habitTokens = Set(SmartText.tokens(normHabit)).filter { $0.count >= 3 }
                let overlapClean = habitTokens.intersection(cleanTokens)
                let overlapRaw = habitTokens.intersection(rawTokens)
                let overlapCount = max(overlapClean.count, overlapRaw.count)
                if overlapCount > 0 && !habitTokens.isEmpty {
                    score = 40 + (overlapCount * 20)
                }
            }

            if score >= 50 {
                if best == nil || score > best!.score {
                    best = HabitMatchCandidate(
                        habitID: habit.id,
                        habitName: habit.name,
                        unit: habit.unit,
                        isDuration: habit.isDuration,
                        isCounted: habit.isCounted,
                        score: score
                    )
                }
            }
        }
        return best
    }

    // MARK: - تحليل عنصر مفرد

    private static func parseSingle(
        _ trimmed: String,
        defaultKind: CaptureKind,
        forcedKind: CaptureKind? = nil
    ) -> CaptureParseResult {
        let normalized = SmartText.normalize(trimmed)
        let tokens = SmartText.tokens(normalized)

        let dateDetection = SmartDateResolver.detect(in: normalized)
        let taskDetection = SmartTaskParser.parse(trimmed)
        let habitDetection = SmartHabitParser.parse(trimmed)
        let goalDetection = SmartGoalParser.parse(trimmed)
        let sleepWindow = detectSleepWindow(in: trimmed, normalized: normalized)
        let smartAmount = extractSmartAmount(from: trimmed)

        let hasCurrency = containsCurrency(in: trimmed, tokens: tokens)
        let hasFinancePrepositionAmount = hasPrepositionAmount(in: trimmed)

        // حساب النقاط لكل تصنيف
        var scores: [CaptureKind: Int] = [
            .task: 0,
            .habit: 0,
            .finance: 0,
            .sleep: 0,
            .goal: 0
        ]

        // 1) النوم
        let sleepHits = countMatches(in: tokens, against: sleepWords)
        if sleepHits > 0 { scores[.sleep, default: 0] += sleepHits * 4 }
        if sleepWindow != nil { scores[.sleep, default: 0] += 8 }

        // 2) المالية
        let incomeHits = countMatches(in: tokens, against: strongIncomeWords)
        let expenseHits = countMatches(in: tokens, against: strongExpenseWords)
        let expenseNounHits = countMatches(in: tokens, against: expenseNounHints)
        let transferHits = countMatches(in: tokens, against: transferWords)
        let ambiguousHits = countMatches(in: tokens, against: ambiguousFinanceWords)

        let hasAmountSignal = smartAmount != nil
        let hasStrongFinanceContext = incomeHits > 0 || expenseHits > 0 || hasCurrency || hasFinancePrepositionAmount

        if incomeHits > 0 { scores[.finance, default: 0] += incomeHits * 5 }
        if expenseHits > 0 { scores[.finance, default: 0] += expenseHits * 5 }
        if hasCurrency { scores[.finance, default: 0] += 5 }
        if hasFinancePrepositionAmount { scores[.finance, default: 0] += 4 }

        if hasAmountSignal {
            // وجود مبلغ رقمي غير متبوع بوحدة كمية/زمن يعزز المالية بقوة، إلا إذا كان نص نوم صريحاً.
            if sleepHits == 0 && (habitDetection?.kindRaw == nil) {
                scores[.finance, default: 0] += 4
            }
            if expenseNounHits > 0 { scores[.finance, default: 0] += expenseNounHits * 3 }
        }

        // الكلمات الملتبسة (مشروع، عميل، استلام، تحويل، بيع...) لا تضيف نقاطاً للمالية إلا بوجود إشارة ثانية!
        if ambiguousHits > 0 && (hasAmountSignal || hasCurrency || hasStrongFinanceContext) {
            scores[.finance, default: 0] += ambiguousHits * 3
        }
        if transferHits > 0 && (hasAmountSignal || hasCurrency || containsAccountCue(in: tokens)) {
            scores[.finance, default: 0] += 4
        }

        // 3) العادات
        let habitHits = countMatches(in: tokens, against: habitWords)
        if habitHits > 0 { scores[.habit, default: 0] += habitHits * 4 }
        if let habitDetection, habitDetection.hasAnySignal {
            if habitDetection.kindRaw == 1 || habitDetection.kindRaw == 3 {
                scores[.habit, default: 0] += 5
            } else if habitDetection.kindRaw == 2 && scores[.sleep, default: 0] == 0 {
                // إذا ذُكرت مدة مثل «قراءة 20 دقيقة» أو اقترنت بكلمة عادة، نعطيها نقاط عادة واضحة
                scores[.habit, default: 0] += (habitHits > 0 || habitDetection.cue != nil || habitDetection.weekdays != nil) ? 5 : 2
            }
            if habitDetection.cue != nil { scores[.habit, default: 0] += 4 }
            if habitDetection.weekdays != nil { scores[.habit, default: 0] += 4 }
        }

        // 4) الأهداف
        let goalHits = countMatches(in: tokens, against: goalWords)
        if goalHits > 0 { scores[.goal, default: 0] += goalHits * 4 }
        if let goalDetection, goalDetection.hasAnySignal {
            scores[.goal, default: 0] += 5
        }

        // 5) المهام
        let taskHits = countMatches(in: tokens, against: taskWords)
        if taskHits > 0 { scores[.task, default: 0] += taskHits * 4 }
        if let taskDetection, taskDetection.hasAnySignal {
            if taskDetection.dayOffset != nil || taskDetection.weekday != nil {
                scores[.task, default: 0] += 3
            }
            if taskDetection.timeMinutes != nil {
                scores[.task, default: 0] += 3
            }
            if taskDetection.priorityRaw != nil {
                scores[.task, default: 0] += 3
            }
        }

        // اختيار الأعلى نقاطاً أو احترام forcedKind
        let sorted = scores.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            if lhs.key == defaultKind { return true }
            if rhs.key == defaultKind { return false }
            return kindTieBreakOrder(lhs.key) < kindTieBreakOrder(rhs.key)
        }

        let topScore = sorted.first?.value ?? 0
        let secondScore = sorted.dropFirst().first?.value ?? 0
        let autoTopKind = topScore == 0 ? defaultKind : sorted[0].key
        let effectiveKind = forcedKind ?? autoTopKind

        let confidence: CaptureConfidence
        if forcedKind != nil {
            confidence = .high
        } else if topScore >= 6 && (topScore - secondScore) >= 3 {
            confidence = .high
        } else if topScore >= 3 {
            confidence = .medium
        } else {
            confidence = .low
        }

        let alternatives: [CaptureKind] = sorted
            .filter { $0.key != effectiveKind && $0.value > 0 && ($0.value >= topScore - 3) }
            .prefix(2)
            .map(\.key)

        // تحديد الدخل/المصروف/التحويل للمالية
        let isTransfer = transferHits > 0 && (hasAmountSignal || hasCurrency || containsAccountCue(in: tokens))
        let isIncome = !isTransfer && incomeHits > 0 && incomeHits >= expenseHits

        // تنظيف العنوان بحسب النوع الفعلي
        let cleanedTitle: String = {
            switch effectiveKind {
            case .task:
                return taskDetection?.title ?? trimmed
            case .habit:
                return habitDetection?.name ?? trimmed
            case .goal:
                return goalDetection?.title ?? trimmed
            case .finance:
                return cleanFinanceTitle(from: trimmed, amount: smartAmount)
            case .sleep:
                return trimmed
            }
        }()

        return CaptureParseResult(
            rawText: trimmed,
            kind: effectiveKind,
            confidence: confidence,
            alternativeKinds: alternatives,
            cleanTitle: cleanedTitle.isEmpty ? trimmed : cleanedTitle,
            dayOffset: dateDetection?.dayOffset,
            weekday: dateDetection?.weekday,
            timeMinutes: taskDetection?.timeMinutes,
            timeLabel: taskDetection?.timeLabel,
            priorityRaw: taskDetection?.priorityRaw,
            estimatedMinutes: taskDetection?.estimatedMinutes,
            habitKindRaw: habitDetection?.kindRaw,
            habitTarget: habitDetection?.target,
            habitUnit: habitDetection?.unit ?? "",
            habitCue: habitDetection?.cue,
            habitWeekdays: habitDetection?.weekdays,
            amount: smartAmount,
            isIncome: isIncome,
            isTransfer: isTransfer,
            sleepDurationMinutes: sleepWindow?.durationMinutes ?? (effectiveKind == .sleep ? SmartDurationParser.detect(in: trimmed)?.minutes : nil),
            sleepBedHour: sleepWindow?.bedHour,
            sleepBedMinute: sleepWindow?.bedMinute,
            sleepWakeHour: sleepWindow?.wakeHour,
            sleepWakeMinute: sleepWindow?.wakeMinute,
            sleepTimeIsAmbiguous: sleepWindow?.isAmbiguous ?? false,
            goalDeadlineKindRaw: goalDetection?.deadlineKindRaw,
            goalMonths: goalDetection?.months,
            multiItems: []
        )
    }

    private static func kindTieBreakOrder(_ kind: CaptureKind) -> Int {
        switch kind {
        case .task: 0
        case .finance: 1
        case .habit: 2
        case .sleep: 3
        case .goal: 4
        }
    }

    // MARK: - مطابقة الكلمات الكاملة مع تجريد السوابق

    private static func countMatches(in tokens: [String], against dictionary: Set<String>) -> Int {
        var hits = 0
        for token in tokens {
            if dictionary.contains(token) {
                hits += 1
                continue
            }
            if let stripped = stripArabicPrefix(token), dictionary.contains(stripped) {
                hits += 1
            }
        }
        return hits
    }

    private static func stripArabicPrefix(_ token: String) -> String? {
        let prefixes = ["وال", "بال", "كال", "فال", "لل", "ال", "و", "ب", "ل", "ف", "ك"]
        for prefix in prefixes where token.hasPrefix(prefix) {
            let remainder = String(token.dropFirst(prefix.count))
            if remainder.count >= 3 {
                return remainder
            }
        }
        return nil
    }

    private static func containsAccountCue(in tokens: [String]) -> Bool {
        let cues: Set<String> = ["حساب", "بنك", "مصرف", "ادخار", "توفير", "محفظه", "كاش", "savings", "bank", "wallet"]
        return countMatches(in: tokens, against: cues) > 0
    }

    private static func containsCurrency(in raw: String, tokens: [String]) -> Bool {
        if raw.contains("$") || raw.contains("ر.س") { return true }
        return countMatches(in: tokens, against: currencyTokens) > 0
    }

    private static func hasPrepositionAmount(in raw: String) -> Bool {
        let text = SmartText.digits(raw)
        let pattern = #"(?:^|\s)بـ?\s*\d+(?:\.\d+)?"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: - استخراج المبلغ المالي بذكاء

    /// يستخرج المبلغ المالي متجاهلاً الأرقام المتبوعة بوحدات كمية أو زمنية (مثل «3 كيلو» أو «20 دقيقة»).
    static func extractSmartAmount(from raw: String) -> Double? {
        let text = SmartText.digits(raw)
        guard let regex = try? NSRegularExpression(
            pattern: #"(?<![A-Za-z\p{Arabic}\d])(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?(?![A-Za-z\p{Arabic}\d])"#
        ) else {
            return nil
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, range: range)
        guard !matches.isEmpty else { return nil }

        struct Candidate {
            let value: Double
            let priority: Int
        }

        var candidates: [Candidate] = []

        for match in matches {
            let matchRange = match.range
            let rawNum = nsText.substring(with: matchRange).replacingOccurrences(of: ",", with: "")
            guard let value = Double(rawNum), value > 0 else { continue }

            let afterStart = matchRange.location + matchRange.length
            let afterSub = nsText.substring(from: afterStart).trimmingCharacters(in: .whitespaces)
            let nextWord = SmartText.normalize(afterSub.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "")

            if !nextWord.isEmpty && quantityAndTimeUnits.contains(nextWord) {
                continue
            }

            if afterStart < nsText.length {
                let nextChar = nsText.substring(with: NSRange(location: afterStart, length: 1))
                if nextChar == ":" || nextChar == "٫" { continue }
            }
            if matchRange.location > 0 {
                let prevChar = nsText.substring(with: NSRange(location: matchRange.location - 1, length: 1))
                if prevChar == ":" { continue }
            }

            let beforeSub = nsText.substring(to: matchRange.location).trimmingCharacters(in: .whitespaces)
            let prevWordRaw = beforeSub.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? ""
            let prevWord = SmartText.normalize(prevWordRaw)

            if prevWord == "الساعه" || prevWord == "ساعه" {
                continue
            }

            var priority = 1
            if currencyTokens.contains(nextWord) || afterSub.hasPrefix("$") || afterSub.hasPrefix("ر.س") {
                priority = 3
            } else if prevWordRaw == "ب" || prevWordRaw == "بـ" || beforeSub.hasSuffix("ب") || beforeSub.hasSuffix("بـ") {
                priority = 2
            } else if currencyTokens.contains(prevWord) {
                priority = 3
            }

            candidates.append(Candidate(value: value, priority: priority))
        }

        return candidates
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
                return true
            }
            .last?
            .value
    }

    private static func cleanFinanceTitle(from raw: String, amount: Double?) -> String {
        var working = SmartText.digits(raw)
        if let amount {
            let intStr = amount.rounded() == amount ? String(Int(amount)) : String(amount)
            let patterns = [
                #"(?:^|\s)بـ?\s*"# + NSRegularExpression.escapedPattern(for: intStr) + #"(?:\s|$)"#,
                #"(?<!\d)"# + NSRegularExpression.escapedPattern(for: intStr) + #"(?:\.\d+)?(?!\d)"#
            ]
            for p in patterns {
                working = working.replacingOccurrences(of: p, with: " ", options: .regularExpression)
            }
        }
        let currencyPattern = #"(?:^|\s)(?:ريال|ريالات|ر\.س|دولار|يورو|درهم|دينار|جنيه|يمني|سعودي|USD|SAR|YER|AED)(?=\s|$)"#
        working = working.replacingOccurrences(of: currencyPattern, with: " ", options: [.regularExpression, .caseInsensitive])
        let cleaned = SmartText.cleanTitle(working, removing: [])

        // إزالة كلمة بادئة عامة مثل «مصروف» أو «دفعت» إذا بقي بعدها اسم واضح (مثل «مصروف 250 مواصلات» -> «مواصلات»)
        let leadingFillers = ["مصروف ", "دفعت ", "اشتريت ", "شريت ", "صرفت ", "expense ", "paid ", "spent "]
        for prefix in leadingFillers {
            if cleaned.lowercased().hasPrefix(prefix) {
                let candidate = String(cleaned.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty { return candidate }
            }
        }
        return cleaned
    }

    // MARK: - تحليل نافذة النوم («نمت 11 وصحيت 7» / «نمت الساعة 11 واستيقظت 7» / «نمت 7 ساعات»)

    struct SleepWindowDetection: Equatable, Sendable {
        var bedHour: Int?
        var bedMinute: Int?
        var wakeHour: Int?
        var wakeMinute: Int?
        var durationMinutes: Int?
        var isAmbiguous: Bool
    }

    static func detectSleepWindow(in raw: String, normalized: String) -> SleepWindowDetection? {
        let digitText = SmartText.digits(raw)

        // نمط «نمت الساعة 11 واستيقظت 7» أو «نمت 11 وصحيت 7»
        let pairPattern = #"(?:نمت|رقدت|slept)\s*(?:الساعة\s*)?(\d{1,2})(?::(\d{2}))?\s*(ص|م|صباحا|مساء|am|pm)?\s*(?:و|ثم|to|-)?\s*(?:صحيت|استيقظت|قمت|فقت|woke(?:\s+up)?)\s*(?:الساعة\s*)?(\d{1,2})(?::(\d{2}))?\s*(ص|م|صباحا|مساء|am|pm)?"#
        if let regex = try? NSRegularExpression(pattern: pairPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: digitText, range: NSRange(digitText.startIndex..<digitText.endIndex, in: digitText)) {
            let ns = digitText as NSString
            let bHourRaw = Int(ns.substring(with: match.range(at: 1))) ?? 23
            let bMin = match.range(at: 2).location != NSNotFound ? (Int(ns.substring(with: match.range(at: 2))) ?? 0) : 0
            let bPeriod = match.range(at: 3).location != NSNotFound ? ns.substring(with: match.range(at: 3)).lowercased() : ""

            let wHourRaw = Int(ns.substring(with: match.range(at: 4))) ?? 7
            let wMin = match.range(at: 5).location != NSNotFound ? (Int(ns.substring(with: match.range(at: 5))) ?? 0) : 0
            let wPeriod = match.range(at: 6).location != NSNotFound ? ns.substring(with: match.range(at: 6)).lowercased() : ""

            let isAmbiguous = bPeriod.isEmpty && wPeriod.isEmpty && bHourRaw <= 12 && wHourRaw <= 12

            var bedHour = bHourRaw % 24
            if ["م", "مساء", "pm"].contains(bPeriod), bedHour < 12 { bedHour += 12 }
            else if bPeriod.isEmpty && bedHour >= 7 && bedHour <= 11 { bedHour += 12 }

            var wakeHour = wHourRaw % 24
            if ["م", "مساء", "pm"].contains(wPeriod), wakeHour < 12 { wakeHour += 12 }

            let bedTotal = bedHour * 60 + bMin
            let wakeTotal = wakeHour * 60 + wMin
            let duration = wakeTotal >= bedTotal ? (wakeTotal - bedTotal) : ((24 * 60 - bedTotal) + wakeTotal)

            return SleepWindowDetection(
                bedHour: bedHour,
                bedMinute: bMin,
                wakeHour: wakeHour,
                wakeMinute: wMin,
                durationMinutes: max(30, duration),
                isAmbiguous: isAmbiguous
            )
        }

        // نمط «نمت 7 ساعات» أو «غفوة 45 دقيقة»
        if countMatches(in: SmartText.tokens(normalized), against: sleepWords) > 0,
           let duration = SmartDurationParser.detect(in: raw.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return SleepWindowDetection(
                bedHour: nil,
                bedMinute: nil,
                wakeHour: nil,
                wakeMinute: nil,
                durationMinutes: max(15, duration.minutes),
                isAmbiguous: false
            )
        }

        return nil
    }

    // MARK: - فصل العناصر المتعددة («خبز 500 وبنزين 3000» أو سطور متعددة)

    private static func detectMultiItems(from raw: String, defaultKind: CaptureKind) -> [CaptureParseResult] {
        let normalized = SmartText.normalize(raw)
        // لا نفصل جملة النوم التي تحتوي «و» بين وقت النوم والاستيقاظ
        if detectSleepWindow(in: raw, normalized: normalized) != nil {
            return []
        }

        let pattern = #"(?:\s*(?:،|؛|,|\n+)\s*|\s+و(?=\s*[\p{Arabic}A-Za-z]))"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = raw as NSString
        let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [] }

        var parts: [String] = []
        var cursor = 0
        for m in matches {
            let sub = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !sub.isEmpty { parts.append(sub) }
            cursor = m.range.location + m.range.length
        }
        let tail = ns.substring(from: cursor).trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { parts.append(tail) }

        guard parts.count >= 2 && parts.count <= 6 else { return [] }

        let parsed = parts.map { parseSingle($0, defaultKind: defaultKind) }
        let allMeaningful = parsed.allSatisfy { item in
            (item.kind == .finance && (item.amount ?? 0) > 0) || item.confidence != .low
        }
        return allMeaningful ? parsed : []
    }
}
