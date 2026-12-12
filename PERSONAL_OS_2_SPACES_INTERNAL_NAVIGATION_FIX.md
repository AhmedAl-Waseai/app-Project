# PERSONAL OS 2 — SPACES INTERNAL NAVIGATION FIX

**المشروع:** Personal OS 2  
**النطاق:** إصلاح التنقل الداخلي لبوابة «المساحات» (`WorkspacesHubView`) على iPhone وmacOS وفق بنية Phase 5A.

---

## 1. السبب الجذري للمشكلة

بعد تتبع المسار الكامل عبر `WorkspacesHubView` و`AppRootView` و`AppShell` و`AppRouter` و`AppSection` و`AppSectionView` و`DeepLinkRouter`، تبيّن وجود سببين متداخلين:

1. **اندفاع تلقائي لوجهة «الأهداف» عند الضغط الأول على تبويب «المساحات» (`AppRootView.swift`):**
   - عند اختيار تبويب «المساحات» من تبويب آخر، كان `iosTabSelection` يستدعي `router.select(.goals)` ثم يصفّر `workspacesPath = []`.
   - لكن مراقب `.onChange(of: router.section)` في `AppRootView` كان يُنفَّذ بعد التعيين مباشرةً، ويرى أن `newSection == .goals` وأن `workspacesPath.last != .goals`، فيدفع `[.goals]` إلى `workspacesPath` تلقائياً.
   - النتيجة: الضغط الأول على «المساحات» كان يفتح شاشة «الأهداف»، والضغط الثاني كان يفرّغ `workspacesPath` ليعرض `WorkspacesHubView`.

2. **تداخل `NavigationStack` داخل شاشات المساحات المرقّاة (`MyLibraryView`, `WellbeingCenterView`, `CollectionsView`, `AnalyticsCenterView`):**
   - في Phase 5A، يغلف `AppRootView` بوابة `WorkspacesHubView` بـ `NavigationStack(path: $workspacesCoordinator.path)` على iPhone (و`NavigationStack` في `detail` على macOS)، ويدفع الوجهات عبر `.navigationDestination(for: AppSection.self) { AppSectionView(section: $0) }`.
   - إلا أن الشاشات الأربع المرقّاة من Phase 4 (`MyLibraryView`, `WellbeingCenterView`, `CollectionsView`, `AnalyticsCenterView`) كانت لا تزال تغلف `body` بـ `NavigationStack` داخلي خاص بها (مصمم أصلاً للعرض كـ `.sheet`)، مما يسبب **تداخل `NavigationStack` داخل `NavigationStack`** ويكسر تسلسل التنقل وزر الرجوع (`Back`) ويؤدي إلى انتقالات غير متوقعة عند الضغط على العناصر.

*(ملاحظة: لم يُعثر على أي استدعاء لـ `openURL` أو `UIApplication.shared.open` أو `NSWorkspace.shared.open` أو `Safari` عند اختيار المساحات في `WorkspacesHubView`؛ جميع روابط `NavigationLink(value: section)` داخلية.)*

---

## 2. مسار التنقل قبل الإصلاح

1. المستخدم على تبويب `اليوم` / `التخطيط` / `العادات` يضغط على تبويب `المساحات`:
   - `iosTabSelection` → `router.select(.goals)` → `.onChange(of: router.section)` → `workspacesPath = [.goals]` → فتح `GoalsView` بدلاً من `WorkspacesHubView`.
2. الضغط مرة أخرى على تبويب `المساحات`:
   - `router.section.isWorkspaceDestination == true` → `workspacesPath = []` → عرض `WorkspacesHubView`.
3. الضغط على أي مساحة من `WorkspacesHubView` (`NavigationLink(value: section)`):
   - يدفع `AppSectionView(section:)` داخل `NavigationStack(path: $workspacesPath)`، لكن الشاشات المرقّاة (`MyLibraryView`, `WellbeingCenterView`, `CollectionsView`, `AnalyticsCenterView`) تفتح `NavigationStack` ثانياً متداخلاً داخل الأول.

---

## 3. الملفات المعدلة

| الملف | التعديل المنفذ |
| :--- | :--- |
| `Core/Navigation/AppRouter.swift` | إضافة `WorkspacesNavigationCoordinator` لإدارة `path` ومنع الدفع التلقائي عند فتح تبويب المساحات مع دعم الروابط العميقة والرجوع. |
| `App/AppRootView.swift` | استبدال `workspacesPath` المباشر بـ `WorkspacesNavigationCoordinator`، ومزامنة `path` و`router.section` و`pendingTappedGoalID` دون دفع غير مقصود. |
| `Features/Library/MyLibraryView.swift` | حصر `NavigationStack` الداخلي بحالة العرض كـ sheet (`showsCloseButton == true`) وإزالته عند الدفع الداخلي. |
| `Features/Wellbeing/WellbeingCenterView.swift` | حصر `NavigationStack` الداخلي بحالة `showsCloseButton == true` وإزالته عند الدفع الداخلي. |
| `Features/Collections/CollectionsView.swift` | حصر `NavigationStack` الداخلي بحالة `showsCloseButton == true` وإزالته عند الدفع الداخلي. |
| `Features/Analytics/AnalyticsCenterView.swift` | حصر `NavigationStack` الداخلي بحالة `showsCloseButton == true` وإزالته عند الدفع الداخلي. |

---

## 4. الوجهة الداخلية لكل مساحة

وفق بنية Phase 5A المعتمدة في `AppSection` و`AppSectionView`:

| المساحة المطلوبة | حالة `AppSection` | الوجهة الداخلية الفعلية | ملاحظات التنفيذ |
| :--- | :--- | :--- | :--- |
| **مكتبتي (Library)** | `.library` | `MyLibraryView` | تبويب «الكتب» داخل `MyLibraryView` |
| **المعرفة (Knowledge)** | `.library` | `MyLibraryView` (قسم «المعرفة والاقتباسات») | جزء مدمج داخل `MyLibraryView` (`LibraryWorkspaceTab.knowledge`) |
| **التركيز (Focus)** | `.wellbeing` | `WellbeingCenterView` (قسم «مركز التركيز») | جزء مدمج داخل `WellbeingCenterView` (`focusCenterCard`) |
| **الرفاهية (Wellbeing)** | `.wellbeing` | `WellbeingCenterView` | المركز الكامل للرفاهية والتركيز والأذكار |
| **المجموعات (Collections)** | `.collections` | `CollectionsView` | إدارة المجموعات الشخصية |
| **الأصول (Assets)** | `.collections` | `CollectionsView` (عناصر الأصول داخل المجموعات) | جزء مدمج داخل `CollectionsView` (`CollectionAssetItem`) |
| **الأهداف / التحليلات / النوم / المالية** | `.goals`, `.analytics`, `.sleep`, `.finance` | `GoalsView`, `AnalyticsCenterView`, `SleepView`, `FinanceView` | تعمل جميعها داخلياً ضمن `NavigationStack` واحد |

---

## 5. الاختبارات المضافة ونتائجها

- **التحقق البرمجي (`swiftc -parse`):** تم فحص جميع الملفات المعدلة الستة (`AppRouter.swift`, `AppRootView.swift`, `MyLibraryView.swift`, `WellbeingCenterView.swift`, `CollectionsView.swift`, `AnalyticsCenterView.swift`) ونجح الفحص بصفر أخطاء (`exit_code: 0`).
- **فحوصات المنطق (`Tools/run-logic-checks.sh`):** تعذّر تشغيلها عبر CommandLineTools لعدم توفر إضافة `SwiftDataMacros` (`SwiftDataMacros.PersistentModelMacro not found`) المرتبطة بـ Xcode الكامل.
- **اختبارات `XCTest` (`Tests/PersonalOSTests/Phase5ANavigationAndTokensTests.swift`):**
  - تعذّر تعديل ملف الاختبار عبر أداة التعديل (`POLICY_DECISION_DENY`) أو تشغيل `xcodebuild test` لعدم توفر `Xcode.app` في بيئة التشغيل الحالية (المسار النشط هو `/Library/Developer/CommandLineTools`).
  - يُنصح بإضافة اختبارات `WorkspacesNavigationCoordinator` و`AppSectionView` في `Phase5ANavigationAndTokensTests.swift` وتشغيل `xcodebuild test` عبر Xcode للتحقق النهائي.

---

## 6. المساحات التي لم تُوجد لها شاشة مستقلة منفصلة

- **المعرفة (Knowledge):** لا توجد شاشة مستقلة باسم `KnowledgeView`؛ المعرفة مدمجة فعلياً كقسم داخل `MyLibraryView` (`LibraryWorkspaceTab.knowledge` — «المعرفة والاقتباسات») وتحت `AppSection.library` («مكتبتي والمعرفة»).
- **التركيز (Focus):** لا توجد شاشة مساحة مستقلة عامة للتركيز؛ مركز التركيز مدمج فعلياً داخل `WellbeingCenterView` تحت `AppSection.wellbeing` («التركيز والرفاهية»)، بينما `FocusTimerView` مخصص لجلسة عادة محددة.
- **الأصول (Assets):** لا توجد شاشة مستقلة باسم `AssetsView`؛ الأصول (`CollectionAssetItem`) مدمجة فعلياً داخل `CollectionsView` تحت `AppSection.collections` («المجموعات والأصول»).
