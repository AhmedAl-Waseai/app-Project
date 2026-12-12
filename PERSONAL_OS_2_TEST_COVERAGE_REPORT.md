# PERSONAL OS 2 — TEST COVERAGE REPORT

**التاريخ:** 2026-12-11  

> **ملاحظة مهمة:** التزاماً بتعليمات المشروع، لم يتم تشغيل `xcodebuild test` من Terminal؛ يتولى المستخدم تشغيل Build (`Cmd+B`) والاختبارات (`Cmd+U`) من Xcode.

## 1. التحقق النحوي المنفذ فعلياً
- تم تشغيل `xcrun swiftc -parse` على **35 ملف Swift** (جميع الملفات المعدلة والجديدة وملفات الاختبار الخمسة للمراحل 5B–5F) وانتهى بنتيجة نجاح (`exit code 0`).
- تم التحقق من صلاحية بنية `app Project.xcodeproj/project.xcproj` عبر `json.loads` وتسجيل جميع الملفات الجديدة (8 ملفات تطبيق + 4 ملفات اختبار).

## 2. ملفات الاختبار المضافة للمراحل 5B–5F
| الملف | النطاق المغطى | حالة التشغيل |
|---|---|---|
| `Tests/PersonalOSTests/Phase5BDashboardTests.swift` | حد 5 أولويات، تثبيت الهدف الرئيسي، سبب نقص البيانات، فترات الخط الزمني، ملخص المساء | أضيف الاختبار ولم يتم تشغيله في Xcode |
| `Tests/PersonalOSTests/Phase5CPlannerTasksIntentionsTests.swift` | صندوق النوايا ومنع التحويل المكرر، تخصيص بداية الأسبوع، مسودة الخطة الأسبوعية | أضيف الاختبار ولم يتم تشغيله في Xcode |
| `Tests/PersonalOSTests/Phase5DHabitsGoalsFocusTests.swift` | دورة حياة `FocusSessionCoordinator`، تأمل العادة والأذكار بدون XP | أضيف الاختبار ولم يتم تشغيله في Xcode |
| `Tests/PersonalOSTests/Phase5EModulesTests.swift` | التحليلات عند نقص البيانات وتجميع أسباب التعثر، حذف الكتاب المتسلسل، تصنيف المالية، ملخص النوم الفارغ | أضيف الاختبار ولم يتم تشغيله في Xcode |
| `Tests/PersonalOSTests/Phase5FAccessibilityRTLTests.swift` | الترجمة الثنائية (AR/EN)، استقلالية طي الفترات، بداية الأسبوع، وحارس منع تكرار النوايا | أضيف الاختبار ولم يتم تشغيله في Xcode |
| `Tests/PersonalOSTests/Phase5ANavigationAndTokensTests.swift` | إضافة 4 اختبارات سلوكية لتدقيق التنقل: تميز `PlanWorkspaceTab`، تهيئة `DailyPlannerView` المضمنة مقابل المستقلة، مرجعية `DailyPriorityStore` دون تكرار، ومنع التحويل المكرر في `IntentionsInboxStore` | تم التحقق عبر `swiftc -parse`؛ بانتظار `Cmd+U` في Xcode |

## 3. تحديث التحقق النحوي (2026-12-12)
- تم تشغيل `xcrun swiftc -parse` بنجاح (`exit code 0`) على الملفات المعدلة في مراجعة تجربة الاستخدام والتنقل (`DailyPlannerView.swift`, `PlanWorkspaceHubView.swift`, `DashboardView.swift`, `DailyTasksView.swift`, `Phase5ANavigationAndTokensTests.swift`).
