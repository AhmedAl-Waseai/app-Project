import Foundation
import Testing
@testable import PersonalOS

struct CaptureParserTests {

    @Test("تجنّب التصنيف المالي الخاطئ للعبارات الملتبسة بدون مبلغ")
    func ambiguousPhrasesDefaultToTaskNotFinance() {
        let cases: [String] = [
            "مراجعة مشروع التخرج",
            "اتصل بالعميل بكرة",
            "استلام الشاحنة من المورد",
            "اجعل الجهاز جاهز",
            "تحويل الملف للمبرمج",
            "موعد الحلاق"
        ]

        for input in cases {
            let result = CaptureParser.parse(input)
            #expect(result != nil)
            #expect(result?.kind == .task, "Expected .task for '\(input)', got \(String(describing: result?.kind))")
        }
    }

    @Test("اتصل بالعميل بكرة يلتقط غداً دون تحويله لمالية")
    func callClientTomorrowCapturesDayOffset() {
        let result = CaptureParser.parse("اتصل بالعميل بكرة")
        #expect(result?.kind == .task)
        #expect(result?.dayOffset == 1)
    }

    @Test("استخراج المبلغ الصحيح وتجاهل أرقام الوحدات")
    func ignoresQuantityUnitNumbersAndExtractsPrice() {
        let result = CaptureParser.parse("اشتريت 3 كيلو سكر 1500")
        #expect(result?.kind == .finance)
        #expect(result?.isIncome == false)
        #expect(result?.amount == 1500)
    }

    @Test("استخراج المبلغ مع الأرقام الهندية والعملة")
    func extractsArabicIndicDigitsWithCurrency() {
        let result = CaptureParser.parse("بنزين ٥٠٠٠ ريال")
        #expect(result?.kind == .finance)
        #expect(result?.isIncome == false)
        #expect(result?.amount == 5000)
    }

    @Test("اكتشاف الدخل المالي الصريح")
    func detectsExplicitIncome() {
        let result = CaptureParser.parse("استلمت راتب 150000")
        #expect(result?.kind == .finance)
        #expect(result?.isIncome == true)
        #expect(result?.amount == 150000)
    }

    @Test("تحليل نافذة النوم نمت 11 وصحيت 7 مع تنبيه الالتباس")
    func detectsSleepWindowAndAmbiguity() {
        let result = CaptureParser.parse("نمت 11 وصحيت 7")
        #expect(result?.kind == .sleep)
        #expect(result?.sleepBedHour == 23)
        #expect(result?.sleepWakeHour == 7)
        #expect(result?.sleepDurationMinutes == 480)
        #expect(result?.sleepTimeIsAmbiguous == true)
    }

    @Test("تحليل نافذة النوم بصيغة نمت الساعة 11 واستيقظت 7")
    func detectsFormalSleepWindow() {
        let result = CaptureParser.parse("نمت الساعة 11 واستيقظت 7")
        #expect(result?.kind == .sleep)
        #expect(result?.sleepBedHour == 23)
        #expect(result?.sleepWakeHour == 7)
        #expect(result?.sleepDurationMinutes == 480)
        #expect(result?.multiItems.isEmpty == true)
    }

    @Test("تحليل الغفوة القصيرة بالدقائق")
    func detectsNapDurationInMinutes() {
        let result = CaptureParser.parse("غفوة 45 دقيقة")
        #expect(result?.kind == .sleep)
        #expect(result?.sleepDurationMinutes == 45)
    }

    @Test("تحليل مدة النوم الصريحة نمت 7 ساعات")
    func detectsExplicitSleepDuration() {
        let result = CaptureParser.parse("نمت 7 ساعات")
        #expect(result?.kind == .sleep)
        #expect(result?.sleepDurationMinutes == 420)
        #expect(result?.sleepTimeIsAmbiguous == false)
    }

    @Test("تحليل العادة مع المدة والإشارة")
    func detectsHabitWithDurationAndCue() {
        let result = CaptureParser.parse("بعد الفجر قراءة 20 دقيقة")
        #expect(result?.kind == .habit)
        #expect(result?.habitKindRaw == 2)
        #expect(result?.habitTarget == 20)
        #expect(result?.habitCue == "بعد صلاة الفجر")
    }

    @Test("فصل العناصر المتعددة في الإدخال المالي السريع")
    func splitsMultiItemFinanceInput() {
        let result = CaptureParser.parse("خبز 500 وبنزين 3000")
        #expect(result?.multiItems.count == 2)
        #expect(result?.multiItems.first?.amount == 500)
        #expect(result?.multiItems.last?.amount == 3000)
    }

    @Test("احترام التحديد اليدوي للنوع forcedKind")
    func respectsForcedKindOverride() {
        let result = CaptureParser.parse("مراجعة الرياضيات غداً", forcedKind: .habit)
        #expect(result?.kind == .habit)
        #expect(result?.confidence == .high)
    }

    @Test("مطابقة العادة القائمة لتسجيل جلسة بدلاً من إنشاء عادة مكررة")
    func matchesExistingHabitForSessionLogging() {
        let readingID = UUID()
        let habits: [(id: UUID, name: String, unit: String, isDuration: Bool, isCounted: Bool)] = [
            (id: readingID, name: "قراءة", unit: "دقيقة", isDuration: true, isCounted: false)
        ]
        let parsed = CaptureParser.parse("قراءة 20 دقيقة")
        #expect(parsed != nil)
        let match = CaptureParser.matchExistingHabit(for: "قراءة 20 دقيقة", cleanTitle: parsed!.cleanTitle, habits: habits)
        #expect(match?.habitID == readingID)
        #expect(match?.habitName == "قراءة")
    }

    @Test("تحليل الهدف مع المدة الزمنية خلال شهرين")
    func detectsGoalWithTwoMonthsDeadline() {
        let result = CaptureParser.parse("إنهاء دورة Swift خلال شهرين")
        #expect(result?.kind == .goal)
        #expect(result?.goalMonths == 2)
        #expect(result?.goalDeadlineKindRaw == 4)
    }

    @Test("تحليل الإدخال الإنجليزي للمهام والمالية والنوم")
    func parsesEnglishInputs() {
        let finance = CaptureParser.parse("coffee 15")
        #expect(finance?.kind == .finance)
        #expect(finance?.amount == 15)

        let sleep = CaptureParser.parse("slept 8 hours")
        #expect(sleep?.kind == .sleep)
        #expect(sleep?.sleepDurationMinutes == 480)
    }
}
