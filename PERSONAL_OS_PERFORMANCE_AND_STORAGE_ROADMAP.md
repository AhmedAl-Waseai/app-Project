# PERSONAL OS — PERFORMANCE AND STORAGE ROADMAP
## تدقيق الأداء والذاكرة والتخزين (فصل صريح بين المقاس والمقدر وغير المقاس)

> **تنبيه منهجي إلزامي:** بيئة التحقق الحالية في هذا الساندبوكس تحتوي على `CommandLineTools` فقط ولا تحتوي على `Xcode.app` أو `Instruments` أو `iOS Simulator`. لذلك:
> - **المقاس فعلياً (Measured):** فحص الصياغة عبر `swiftc -parse` (ناجح) والتحليل الساكن للكود المصدري.
> - **المقدر هندسياً (Estimated):** المخاطر الحسابية والذاكرية المستخلصة من قراءة الحلقات والاستعلامات في الكود.
> - **غير المقاس (Not Measured — Pending Xcode Instruments):** زمن الإقلاع الفعلي (TTFB/Launch Time)، استهلاك الذاكرة الحقيقي (RAM MB)، ومعدل الإطارات (FPS) على الجهاز الحقيقي.

---

## 1. تدقيق استعلامات SwiftData والحلقات (Query & Computation Audit)

| الموقع في الكود | الملاحظة الفنية (تحليل ساكن) | التصنيف | التأثير المقدر (Estimated) | الحل المقترح |
|---|---|---|---|---|
| `DashboardView.swift` | يحتوي على **10 `@Query`** مفتوحة على المستوى الأعلى (`habits`, `tasks`, `goals`, `groups`, `goalLinks`, `taskMetas`, `sleepLogs`, `sleepSchedules`, `financeTransactions`, `financeCategories`, `financeAccounts`, `financeDayStatuses`, `financeObligations` — فعلياً **13 `@Query`**!). | **Estimated Bottleneck** | أي تعديل بسيط في معاملة مالية أو سجل نوم يعيد تقييم جسم `DashboardView` بالكامل بما فيه `RewardEngine.evaluate` و`HabitSmartEngine`. | استخدام `@Query` بنطاقات زمنية (`Predicate` لآخر 30–60 يوماً للمعاملات وسجلات النوم في اللوحة الرئيسية) أو تغليف كل بطاقة في `View` فرعي معزول بـ `@Query` خاص به (P1/P2). |
| `DashboardView.swift` (macOS) | استدعاء `FinanceAnalyticsEngine.summarizeMonth` و`SleepAnalyticsService.summarize` و`HabitSmartEngine.momentumScore` مباشرة داخل `var body` / دوال البناء. | **Estimated** | يعاد الحساب مع كل إعادة رسم للواجهة أو تغيير تحديد يوم في التقويم. | تخزين ملخصات اللوحة في حالة مشتقة تُحدَّث عند تغيّر المدخلات فقط (`.task(id:)` / Memoization) (P1). |
| `RewardEngine.evaluate` (`Habit+Logic.swift`) | يمر على كل `habits` و`logs` و`tasks` و`goals` ويفحص الشارات في كل تقييم. | **Estimated** | مقبول للبيانات الصغيرة (< 500 سجل)، يزداد وزنه مع سنوات من السجلات. | التخزين المؤقت للنتيجة مع إبطالها فقط عند تغير `ActivityLedger` أو الحفظ (P2). |

---

## 2. تدقيق `UserDefaults` والتخزين المحلي (Storage Audit)

1. **`ActivityLedgerPersistence` في `UserDefaults`:**
   - يخزن مصفوفة JSON من `ActivityEventRecord` و`RewardTransaction` مع حد أقصى `maxStoredEvents = 1500`.
   - **المقدر:** مع استخدام يومي مكثف، يمتلئ الحد خلال 4–6 أشهر ويبدأ باقتطاع السجل التاريخي.
   - **الحل:** الترحيل إلى `SwiftData` (`AppSchemaV10`) لإزالة حد الـ 1500 واستخدام استعلامات مفهرسة بالتاريخ.
2. **ملفات PDF (`Application Support/PersonalOSBooks/<UUID>.pdf`):**
   - `PDFReaderView` يستخدم `PDFKit` (`PDFDocument(url:)`) وهو ما يقرأ الملف عند الحاجة (lazy page rendering)، لكن لا توجد آلية لتنظيف الملفات اليتيمة إذا حُذف كتاب أو عادة قراءة من خارج `HabitsView.delete`.
   - **غير مقاس (Not Measured):** استهلاك الذاكرة الفعلي عند فتح ملفات PDF ضخمة (> 100 MB) على iPhone ذي ذاكرة محدودة — يحتاج قياساً بـ `Instruments -> Allocations` في Xcode.
3. **`NumberFormatter` في `FinanceAnalyticsEngine`:**
   - **نقطة قوة مؤكدة في الكود:** يستخدم `cachedFormatters` محمي بـ `NSLock` بدلاً من إنشاء `NumberFormatter` جديد في كل خلية قائمة!

---

## 3. قائمة القياسات المطلوبة فور توفر Xcode على جهاز Mac (Not Measured Checklist)

- [ ] قياس زمن الإقلاع البارد (`App Launch`) عبر Instruments على iPhone حقيقي ببيانات اختبارية (500 عادة/مهمة + 2000 معاملة مالية).
- [ ] قياس استهلاك الذاكرة (`Allocations & Leaks`) أثناء التمرير السريع في `DashboardView` وفتح `PDFReaderView` لملف > 50 MB.
- [ ] قياس أداء `PersonalOSWidgets` والتأكد من عدم تجاوز حد الذاكرة الصارم لـ Widget Extension (~30 MB).
- [ ] قياس استقرار معدل الإطارات (`Core Animation FPS`) في `macOSBentoStudio` و`iPhoneDayDeck` مع تأثيرات الظلال والتدرجات.
