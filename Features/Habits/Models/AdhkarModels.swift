import Foundation
import SwiftUI

nonisolated enum AdhkarPeriod: String, CaseIterable, Identifiable, Codable, Sendable {
    case morning
    case evening
    case sleep
    case wakeup
    case afterPrayer
    case tasbeeh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning:     return "أذكار الصباح"
        case .evening:     return "أذكار المساء"
        case .sleep:       return "أذكار النوم"
        case .wakeup:      return "أذكار الاستيقاظ"
        case .afterPrayer: return "أذكار بعد الصلاة"
        case .tasbeeh:     return "تسابيح وأذكار"
        }
    }

    var shortTitle: String {
        switch self {
        case .morning:     return "الصباح"
        case .evening:     return "المساء"
        case .sleep:       return "النوم"
        case .wakeup:      return "الاستيقاظ"
        case .afterPrayer: return "بعد الصلاة"
        case .tasbeeh:     return "تسابيح"
        }
    }

    var systemImage: String {
        switch self {
        case .morning:     return "sunrise.fill"
        case .evening:     return "moon.stars.fill"
        case .sleep:       return "bed.double.fill"
        case .wakeup:      return "alarm.fill"
        case .afterPrayer: return "hands.sparkles.fill"
        case .tasbeeh:     return "sparkles"
        }
    }

    @MainActor
    var tintColor: Color {
        switch self {
        case .morning:     return AppColors.luminousAmber
        case .evening:     return AppColors.sleepIndigo
        case .sleep:       return AppColors.electricIndigo
        case .wakeup:      return AppColors.brightTeal
        case .afterPrayer: return AppColors.emerald
        case .tasbeeh:     return AppColors.accent
        }
    }

    static func suggestedForCurrentTime(date: Date = .now, calendar: Calendar = .gregorian()) -> AdhkarPeriod {
        let hour = calendar.component(.hour, from: date)
        if hour >= 21 || hour < 3 { return .sleep }
        if hour >= 3 && hour < 12 { return .morning }
        return .evening
    }

    /// يطابق اسم العادة مع فئة الأذكار المناسبة تلقائياً.
    static func matchingHabitName(_ name: String) -> AdhkarPeriod? {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        let keywords: [(String, AdhkarPeriod)] = [
            ("أذكار الصباح", .morning),
            ("اذكار الصباح", .morning),
            ("أذكار المساء", .evening),
            ("اذكار المساء", .evening),
            ("أذكار النوم", .sleep),
            ("اذكار النوم", .sleep),
            ("أذكار الاستيقاظ", .wakeup),
            ("اذكار الاستيقاظ", .wakeup),
            ("أذكار بعد الصلاة", .afterPrayer),
            ("اذكار بعد الصلاة", .afterPrayer),
            ("تسبيح", .tasbeeh),
            ("تسابيح", .tasbeeh),
            ("استغفار", .tasbeeh)
        ]

        for (key, period) in keywords where normalized.localizedStandardContains(key) {
            return period
        }

        if normalized.localizedStandardContains("أذكار") || normalized.localizedStandardContains("اذكار") {
            if normalized.localizedStandardContains("مساء") { return .evening }
            if normalized.localizedStandardContains("نوم") { return .sleep }
            if normalized.localizedStandardContains("استيقاظ") || normalized.localizedStandardContains("صحو") { return .wakeup }
            if normalized.localizedStandardContains("صلاة") { return .afterPrayer }
            if normalized.localizedStandardContains("صباح") { return .morning }
            return suggestedForCurrentTime()
        }

        return nil
    }

    static func isAdhkarHabit(name: String) -> Bool {
        matchingHabitName(name) != nil
    }
}

struct AdhkarItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let text: String
    let benefit: String
    let targetCount: Int
    let periods: [AdhkarPeriod]
    var source: String = "الأذكار النووية / حصن المسلم"
    var authenticity: String = "موثّق"
}

enum AdhkarCatalog {
    static func items(for period: AdhkarPeriod) -> [AdhkarItem] {
        allItems.filter { $0.periods.contains(period) }
    }

    static let allItems: [AdhkarItem] = [
        // MARK: - الصباح والمساء والنوم وبعد الصلاة
        AdhkarItem(
            id: "ayat_kursi",
            title: "آية الكرسي",
            text: "أَعُوذُ بِاللهِ مِنْ الشَّيْطَانِ الرَّجِيمِ: ﴿اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ ۚ لَّهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الْأَرْضِ ۗ مَن ذَا الَّذِي يَشْفَعُ عِندَهُ إِلَّا بِإِذْنِهِ ۚ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ ۖ وَلَا يُحِيطُونَ بِشَيْءٍ مِّنْ عِلْمِهِ إِلَّا بِمَا شَاءَ ۚ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالْأَرْضَ ۖ وَلَا يَئُودُهُ حِفْظُهُمَا ۚ وَهُوَ الْعَلِيُّ الْعَظِيمُ﴾",
            benefit: "حفظ من الله في الصباح والمساء وعند النوم، ولا يزال عليك من الله حافظ حتى تصبح.",
            targetCount: 1,
            periods: [.morning, .evening, .sleep, .afterPrayer]
        ),
        AdhkarItem(
            id: "ikhlas_muawwidhat",
            title: "الإخلاص والمعوذتان",
            text: "قراءة سورة الإخلاص ﴿قُلْ هُوَ اللَّهُ أَحَدٌ﴾، وسورة الفلق ﴿قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ﴾، وسورة الناس ﴿قُلْ أَعُوذُ بِرَبِّ النَّاسِ﴾.",
            benefit: "من قالها ثلاث مرات حين يصبح وحين يمسي كفته من كل شيء، ويُستحب النفث في الكفين والمسح عند النوم.",
            targetCount: 3,
            periods: [.morning, .evening, .sleep]
        ),
        AdhkarItem(
            id: "sayyid_istighfar",
            title: "سيد الاستغفار",
            text: "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ.",
            benefit: "من قالها موقناً بها فمات من يومه أو ليلته دخل الجنة.",
            targetCount: 1,
            periods: [.morning, .evening]
        ),
        AdhkarItem(
            id: "asbahna_amsayna",
            title: "ذكر الصباح / المساء",
            text: "أَصْبَحْنَا وَأَصْبَحَ (أَمْسَيْنَا وَأَمْسَى) الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذَا الْيَوْمِ وَخَيْرَ مَا بَعْدَهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذَا الْيَوْمِ وَشَرِّ مَا بَعْدَهُ.",
            benefit: "افتتاح اليوم أو الليلة بتفويض الأمر لله والاستعاذة من الشرور.",
            targetCount: 1,
            periods: [.morning, .evening]
        ),
        AdhkarItem(
            id: "raditu_billah",
            title: "الرضا بالله والإسلام ومحمد ﷺ",
            text: "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا.",
            benefit: "من قالها ثلاثاً حين يصبح وحين يمسي كان حقاً على الله أن يرضيه يوم القيامة.",
            targetCount: 3,
            periods: [.morning, .evening]
        ),
        AdhkarItem(
            id: "bismillah_la_yadur",
            title: "بسم الله الذي لا يضر مع اسمه شيء",
            text: "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ.",
            benefit: "من قالها ثلاثاً لم يضره شيء بإذن الله.",
            targetCount: 3,
            periods: [.morning, .evening]
        ),
        AdhkarItem(
            id: "hasbi_allah",
            title: "حسبي الله لا إله إلا هو",
            text: "حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ.",
            benefit: "من قالها سبع مرات كفاه الله ما أهمه من أمر الدنيا والآخرة.",
            targetCount: 7,
            periods: [.morning, .evening]
        ),
        AdhkarItem(
            id: "ya_hayyu_ya_qayyum",
            title: "يا حي يا قيوم برحمتك أستغيث",
            text: "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ.",
            benefit: "طلب العون والإصلاح الكامل في كل شأن.",
            targetCount: 1,
            periods: [.morning, .evening]
        ),
        AdhkarItem(
            id: "subhan_allah_wa_bihamdihi",
            title: "سبحان الله وبحمده",
            text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ.",
            benefit: "من قالها مئة مرة حُطت خطاياه وإن كانت مثل زبد البحر.",
            targetCount: 100,
            periods: [.morning, .evening, .tasbeeh]
        ),
        AdhkarItem(
            id: "tahlil_100",
            title: "لا إله إلا الله وحده لا شريك له",
            text: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.",
            benefit: "كانت له عدل عشر رقاب، وكتبت له مئة حسنة، ومحيت عنه مئة سيئة، وكانت له حرزاً من الشيطان.",
            targetCount: 100,
            periods: [.morning, .evening, .tasbeeh]
        ),
        AdhkarItem(
            id: "salat_ala_nabi",
            title: "الصلاة على النبي ﷺ",
            text: "اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ.",
            benefit: "من صلى علي حين يصبح عشراً وحين يمسي عشراً أدركته شفاعتي يوم القيامة.",
            targetCount: 10,
            periods: [.morning, .evening, .tasbeeh]
        ),
        AdhkarItem(
            id: "kalimat_tammat",
            title: "أعوذ بكلمات الله التامات",
            text: "أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ.",
            benefit: "تُقال ثلاث مرات في المساء للتحصين من كل شر.",
            targetCount: 3,
            periods: [.evening]
        ),

        // MARK: - أذكار النوم
        AdhkarItem(
            id: "sleep_last_baqarah",
            title: "الآيتان الأخيرتان من سورة البقرة",
            text: "﴿آمَنَ الرَّسُولُ بِمَا أُنزِلَ إِلَيْهِ مِن رَّبِّهِ وَالْمُؤْمِنُونَ ۚ كُلٌّ آمَنَ بِاللَّهِ وَمَلَائِكَتِهِ وَكُتُبِهِ وَرُسُلِهِ...﴾ إلى آخر السورة.",
            benefit: "من قرأهما في ليلة كفتاه.",
            targetCount: 1,
            periods: [.sleep]
        ),
        AdhkarItem(
            id: "sleep_bismika_rabbi",
            title: "باسمك ربي وضعت جنبي",
            text: "بِاسْمِكَ رَبِّي وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، فَإِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ.",
            benefit: "تفويض الروح لله عند النوم وطلب الحفظ والرحمة.",
            targetCount: 1,
            periods: [.sleep]
        ),
        AdhkarItem(
            id: "sleep_allahumma_qini",
            title: "اللهم قني عذابك",
            text: "اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ.",
            benefit: "يُقال ثلاث مرات عند وضع اليد اليمنى تحت الخد الأيمن.",
            targetCount: 3,
            periods: [.sleep]
        ),
        AdhkarItem(
            id: "sleep_tasbeeh_33",
            title: "تسبيح النوم (33 - 33 - 34)",
            text: "سُبْحَانَ اللَّهِ (33)، وَالْحَمْدُ لِلَّهِ (33)، وَاللَّهُ أَكْبَرُ (34).",
            benefit: "أوصى بها النبي ﷺ فاطمة وعلياً رضي الله عنهما عند المنام، وهي خير من خادم.",
            targetCount: 100,
            periods: [.sleep]
        ),
        AdhkarItem(
            id: "sleep_aslamtu_nafsi",
            title: "اللهم أسلمت نفسي إليك",
            text: "اللَّهُمَّ أَسْلَمْتُ نَفْسِي إِلَيْكَ، وَفَوَّضْتُ أَمْرِي إِلَيْكَ، وَوَجَّهْتُ وَجْهِي إِلَيْكَ، وَأَلْجَأْتُ ظَهْرِي إِلَيْكَ، رَغْبَةً وَرَهْبَةً إِلَيْكَ، لَا مَلْجَأَ وَلَا مَنْجَا مِنْكَ إِلَّا إِلَيْكَ، آمَنْتُ بِكِتَابِكَ الَّذِي أَنْزَلْتَ، وَبِنَبِيِّكَ الَّذِي أَرْسَلْتَ.",
            benefit: "من قالها عند منامه فمات من ليلته مات على الفطرة.",
            targetCount: 1,
            periods: [.sleep]
        ),

        // MARK: - أذكار الاستيقاظ
        AdhkarItem(
            id: "wakeup_alhamdulillah",
            title: "الحمد لله الذي أحيانا",
            text: "الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ.",
            benefit: "أول ما يُقال عند الاستيقاظ شكراً لله على نعمة الحياة الجديدة.",
            targetCount: 1,
            periods: [.wakeup]
        ),
        AdhkarItem(
            id: "wakeup_afani",
            title: "الحمد لله الذي عافاني في جسدي",
            text: "الْحَمْدُ لِلَّهِ الَّذِي عَافَانِي فِي جَسَدِي، وَرَدَّ عَلَيَّ رُوحِي، وَأَذِنَ لِي بِذِكْرِهِ.",
            benefit: "استشعار نعمة العافية وذكر الله من أول لحظة في اليوم.",
            targetCount: 1,
            periods: [.wakeup]
        ),
        AdhkarItem(
            id: "wakeup_tahlil_maghfirah",
            title: "ذكر التهليل والاستغفار عند الاستيقاظ",
            text: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ. اللَّهُمَّ اغْفِرْ لِي.",
            benefit: "من تعارّ من الليل فقالها ثم دعا استُجيب له، فإن توضأ وصلى قُبلت صلاته.",
            targetCount: 1,
            periods: [.wakeup]
        ),

        // MARK: - أذكار بعد الصلاة
        AdhkarItem(
            id: "prayer_istighfar",
            title: "أستغفر الله (ثلاثاً)",
            text: "أَسْتَغْفِرُ اللَّهَ (ثَلَاثاً)، اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ.",
            benefit: "ما كان يقوله النبي ﷺ فور انصرافه من كل صلاة مكتوبة.",
            targetCount: 3,
            periods: [.afterPrayer]
        ),
        AdhkarItem(
            id: "prayer_la_ilaha_illallah",
            title: "لا إله إلا الله لا مانع لما أعطيت",
            text: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، اللَّهُمَّ لَا مَانِعَ لِمَا أَعْطَيْتَ، وَلَا مُعْطِيَ لِمَا مَنَعْتَ، وَلَا يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ.",
            benefit: "تحقيق التوكل واليقين بأن العطاء والمنع بيد الله وحده.",
            targetCount: 1,
            periods: [.afterPrayer]
        ),
        AdhkarItem(
            id: "prayer_tasbeeh_33",
            title: "سبحان الله 33 · الحمد لله 33 · الله أكبر 33",
            text: "سُبْحَانَ اللَّهِ (33)، وَالْحَمْدُ لِلَّهِ (33)، وَاللَّهُ أَكْبَرُ (33)، ثُمَّ تَمَامُ الْمِئَةِ: لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.",
            benefit: "من قالها دبر كل صلاة غُفرت خطاياه وإن كانت مثل زبد البحر.",
            targetCount: 100,
            periods: [.afterPrayer]
        ),
        AdhkarItem(
            id: "prayer_muawwidhat",
            title: "الإخلاص والفلق والناس بعد الصلاة",
            text: "قراءة سورة الإخلاص، وسورة الفلق، وسورة الناس مرة واحدة دبر كل صلاة (وثلاثاً بعد الفجر والمغرب).",
            benefit: "أمر النبي ﷺ بقراءة المعوذات دبر كل صلاة.",
            targetCount: 1,
            periods: [.afterPrayer]
        ),

        // MARK: - تسابيح وأذكار عامة
        AdhkarItem(
            id: "tasbeeh_kalimatan",
            title: "سبحان الله وبحمده، سبحان الله العظيم",
            text: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ.",
            benefit: "كلمتان خفيفتان على اللسان، ثقيلتان في الميزان، حبيبتان إلى الرحمن.",
            targetCount: 33,
            periods: [.tasbeeh]
        ),
        AdhkarItem(
            id: "tasbeeh_hawqala",
            title: "لا حول ولا قوة إلا بالله",
            text: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ.",
            benefit: "كنز من كنوز الجنة، وتفويض القوة والعون لله في كل أمر.",
            targetCount: 33,
            periods: [.tasbeeh]
        ),
        AdhkarItem(
            id: "tasbeeh_istighfar_general",
            title: "أستغفر الله العظيم وأتوب إليه",
            text: "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ.",
            benefit: "طوبى لمن وجد في صحيفته استغفاراً كثيراً، وهو مفتاح الفرج والرزق.",
            targetCount: 100,
            periods: [.tasbeeh]
        )
    ]
}

/// حفظ تقدم الأذكار اليومي حسب `DayKey` والفترة (الصباح، المساء، النوم، الاستيقاظ، بعد الصلاة، تسابيح).
enum AdhkarProgressStore {
    private static let storageKey = "personalos.adhkar.progress.v2"

    private struct StoredState: Codable {
        var dayKey: String
        var countsByPeriod: [String: [String: Int]]
    }

    private static func loadState(for day: DayKey, defaults: UserDefaults = .standard) -> StoredState {
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(StoredState.self, from: data),
           decoded.dayKey == day.rawValue {
            return decoded
        }
        return StoredState(dayKey: day.rawValue, countsByPeriod: [:])
    }

    private static func saveState(_ state: StoredState, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: storageKey)
    }

    static func counts(for period: AdhkarPeriod, on day: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> [String: Int] {
        let state = loadState(for: day, defaults: defaults)
        return state.countsByPeriod[period.rawValue] ?? [:]
    }

    static func increment(itemID: String, target: Int, period: AdhkarPeriod, on day: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> [String: Int] {
        var state = loadState(for: day, defaults: defaults)
        var map = state.countsByPeriod[period.rawValue] ?? [:]
        let current = map[itemID] ?? 0
        map[itemID] = min(current + 1, target)
        state.countsByPeriod[period.rawValue] = map
        saveState(state, defaults: defaults)
        return map
    }

    /// التراجع عن آخر ضغطة على ذكر معين في الجلسة الحالية.
    static func decrement(itemID: String, period: AdhkarPeriod, on day: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> [String: Int] {
        var state = loadState(for: day, defaults: defaults)
        var map = state.countsByPeriod[period.rawValue] ?? [:]
        let current = map[itemID] ?? 0
        map[itemID] = max(0, current - 1)
        state.countsByPeriod[period.rawValue] = map
        saveState(state, defaults: defaults)
        return map
    }

    static func reset(period: AdhkarPeriod, on day: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> [String: Int] {
        var state = loadState(for: day, defaults: defaults)
        state.countsByPeriod[period.rawValue] = [:]
        saveState(state, defaults: defaults)
        return [:]
    }

    static func completionSummary(for period: AdhkarPeriod, on day: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> (done: Int, total: Int) {
        let items = AdhkarCatalog.items(for: period)
        let counts = counts(for: period, on: day, defaults: defaults)
        let done = items.filter { (counts[$0.id] ?? 0) >= $0.targetCount }.count
        return (done, items.count)
    }
}

/// سجل جلسة أذكار تاريخية للتقارير الأسبوعية والشهرية.
nonisolated struct AdhkarSessionRecord: Identifiable, Codable, Equatable, Sendable {
    var id: String { "\(period.rawValue)|\(dayKey)" }
    var period: AdhkarPeriod
    var dayKey: String
    var completedItems: Int
    var totalItems: Int
    var durationSeconds: Int = 0
    var isCompleted: Bool
    var updatedAt: Date = .now
}

nonisolated enum AdhkarHistoryStore {
    static let storageKey = "personalos.adhkar.history.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [AdhkarSessionRecord] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([AdhkarSessionRecord].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.dayKey > $1.dayKey }
    }

    static func saveAll(_ records: [AdhkarSessionRecord], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func recordSession(_ session: AdhkarSessionRecord, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        if let idx = all.firstIndex(where: { $0.id == session.id }) {
            all[idx] = session
        } else {
            all.insert(session, at: 0)
        }
        saveAll(all, defaults: defaults)
    }

    static func summary(lastDays: Int, endingOn today: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> (sessionsCompleted: Int, totalSessions: Int, activeDays: Int) {
        let all = loadAll(defaults: defaults)
        let minDay = today.adding(days: -(max(1, lastDays) - 1))
        let inWindow = all.filter {
            guard let day = DayKey(rawValue: $0.dayKey) else { return false }
            return day >= minDay && day <= today
        }
        let completed = inWindow.filter(\.isCompleted).count
        let activeDays = Set(inWindow.filter { $0.completedItems > 0 }.map(\.dayKey)).count
        return (completed, inWindow.count, activeDays)
    }
}
