# تفعيل الـ Widgets والروابط العميقة والمزامنة (خطوات Xcode)

## 1) تفعيل مجموعة الـ Widgets والروابط العميقة (`personalos://`)

> ملاحظة: هدف `PersonalOSWidgetsExtension` وملفات الـ Entitlements ومجموعة التطبيق (`group.com.ahmedalwaseai.personalos`) وعضوية الملفات المشتركة مضافة ومفعّلة مسبقاً في `project.xcproj`. تأكد فقط من النقاط التالية في Xcode:

1. **تسجيل URL Scheme في هدف التطبيق (`app Project`):**
   - اختر هدف `app Project` ▸ تبويب **Info** ▸ **URL Types** ▸ اضغط **+**.
   - في حقل **URL Schemes** اكتب: `personalos`، وفي **Identifier** اكتب: `com.ahmedalwaseai.personalos`.
   - *(ملاحظة: لم يُضف هذا الإعداد بعد في `project.xcproj`، لذا يلزم إضافته يدوياً في Xcode).*
2. **التحقق من App Groups للهدفين:**
   - اختر هدف `app Project` ▸ **Signing & Capabilities** ▸ تأكد من وجود **App Groups** ومجموعة `group.com.ahmedalwaseai.personalos`.
   - اختر هدف `PersonalOSWidgetsExtension` ▸ **Signing & Capabilities** ▸ تأكد من وجود نفس المجموعة `group.com.ahmedalwaseai.personalos` بالضبط.
3. **التحقق من Target Membership للملفات المشتركة (مفعّلة في `project.xcproj`):**
   - هدفا **`app Project`** و**`PersonalOSWidgetsExtension`** معاً:
     - `Core/Shared/WidgetSnapshot.swift`
     - `Core/Shared/WidgetSnapshotV2.swift`
     - `Core/Shared/WidgetDeepLinks.swift`
     - `Core/Shared/WidgetKinds.swift`
     - `Core/Shared/AdhkarWidgetPeriodResolver.swift`
     - `Core/Shared/WidgetTimelineDates.swift`
     - `Core/Utilities/DayKey.swift`
   - هدف **`PersonalOSWidgetsExtension`** فقط:
     - `PersonalOSWidgets/PersonalOSWidgets.swift` (`PersonalOSWidgetBundle`)
     - `PersonalOSWidgets/WidgetSupport.swift`
     - `PersonalOSWidgets/TodayWidget.swift`
     - `PersonalOSWidgets/TasksWidget.swift`
     - `PersonalOSWidgets/GoalWidget.swift`
     - `PersonalOSWidgets/AdhkarWidget.swift`
     - `PersonalOSWidgets/ReadingWidget.swift`
     - `PersonalOSWidgets/Localizable.xcstrings` (Resources)
4. **قائمة التحقق اليدوية على الجهاز أو المحاكي:**
   - شغّل التطبيق مرة واحدة بعد البناء لتوليد لقطتي `widgetSnapshot.v1` و`widgetSnapshot.v2`.
   - أضف الودجتات الخمسة (اليوم، المهام، الهدف، الأذكار، القراءة) على الشاشة الرئيسية بأحجامها المختلفة.
   - اضغط على كل ودجت وعنصر وتحقق من فتح المسار الصحيح (`home`، `habit/<id>`، `task/<id>`، `goal/<id>`، `adhkar/morning|evening`، `book/<id>`).
   - أضف ودجتات شاشة القفل (`accessoryCircular` / `accessoryRectangular`) وتحقق من عدم ظهور أي نصوص حساسة أو تفاصيل أذكار أو عادات تعافٍ.
   - بدّل بين الوضع الفاتح والداكن وتأكد من وضوح الخلفية والنصوص واتجاه RTL.
   - اختبر تغيّر اليوم (أو تقديم ساعة المحاكي بعد منتصف الليل) للتأكد من ظهور حالة «افتح التطبيق لتحديث يومك» بدل الأرقام القديمة.

ملاحظة: الـ Widgets تقرأ اللقطات من App Group فقط ولا تعدّل بيانات SwiftData مباشرة. إذا تغيّر اليوم ولم يُفتح التطبيق بعد، تعرض رسالة «افتح Personal OS لتحديث يومك».

---

## 2) مزامنة iCloud (تحتاج حساب Apple Developer مدفوع)

1. هدف التطبيق ▸ Signing & Capabilities ▸ **iCloud** ▸ فعّل **CloudKit** ▸ أضف حاوية `iCloud.com.ahmedalwaseai.personalos`.
2. فعّل **Background Modes ▸ Remote notifications** (iOS).
3. في `App/AppConfig.swift` ضع المعرّف: `cloudKitContainerID = "iCloud.com.ahmedalwaseai.personalos"`.
4. قبل تفعيلها: خذ نسخة احتياطية من بياناتك.

## تنبيهات قبل تفعيل المزامنة

- المجموعات الافتراضية (صباحي/دراسي/مسائي) تُنشأ على كل جهاز، فبعد المزامنة ستتكرر. نحتاج خطوة دمج قبل الاعتماد على المزامنة.
- علاقة `Habit.logs` مصفوفة غير اختيارية. لو اشتكى CloudKit من العلاقات، نحوّلها إلى اختيارية.
