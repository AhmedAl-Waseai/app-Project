# PERSONAL OS — UI/UX & PRODUCT ROADMAP
## تدقيق الهوية البصرية، تفكيك التعقيد، وتجربة المنصات (iPhone + iPad + macOS)

---

## 1. تدقيق الهوية البصرية الحالية مقابل التصميم المعتمد

- **الملاحظات الإيجابية في الكود الحالي:**
  - `DashboardView.swift` على iPhone وmacOS يطبق بنجاح مبادئ `VISUAL_IDENTITY.md` (ألوان متكيفة، `AppColors`، `AppGradient`، `AppGlassSurface` لـ iOS 26+ مع fallback أنيق، و`Bento Studio` متكامل على macOS).
  - دعم ممتاز لـ RTL واللغة العربية (`ArabicCount`, `AppLocale`) مع `Dynamic Type` (`dynamicTypeSize.isAccessibilitySize`) في بطاقات لوحة التحكم.
- **نقاط الضعف البصرية وتجربة المستخدم المؤكدة:**
  1. **تضخم `HabitsView.swift`:** 12 `.sheet(` داخل شاشة واحدة تجعل التجربة متقطعة وتشتت المستخدم بين نوافذ فرعية (الأذكار، التقارير، المجموعات، الروتينات، المؤقت، القراءة، SOS).
  2. **غياب شاشة `MyLibraryView`:** قراءة PDF مرتبطة فقط كـ Sheet من عادة قراءة، ولا يوجد مكان لتصفح المكتبة الكاملة، الكتب المكتملة، أو الاقتباسات.
  3. **تكرار واجهات الروتين والتركيز:** وجود `RoutinesWorkspaceView` في ملفين و`HabitFocusTimerSheet` مكرر عن `FocusTimerView`.
  4. **غياب المخطط اليومي والتقويم الموحد:** لا توجد واجهة موحدة لرؤية المهام والعادات والالتزامات المالية والنوم على خط زمني واحد (يوم/أسبوع/شهر) على iPhone وiPad.
  5. **تجربة iPad غير مخصصة:** iPad يعرض `TabView` مضغوطاً بدلاً من `NavigationSplitView` ولوحة Inspector.

---

## 2. خارطة تحسين تجربة المستخدم (UI/UX Product Roadmap)

### 2.1 تفكيك `HabitsView` وتوحيد الشاشات الفرعية (P1)
- استخراج `HabitSheetsCoordinator` لتقليص عدد `.sheet(` في `HabitsView` من 12 إلى موزع حالات نظيف.
- حذف `HabitFocusTimerSheet` وتمرير `Habit` إلى `FocusTimerView.swift` الموحد.
- توحيد `RoutinesWorkspaceView` و`RoutineEditorView` في `Features/Routines/`.

### 2.2 إطلاق شاشة "مكتبتي" (`MyLibraryView`) (P1)
- عرض الكتب حسب الحالة (`أقرأه الآن`، `قائمة الانتظار`، `مكتمل`).
- بطاقة تقدم لكل كتاب (`currentPage / totalPages`) + زر **"متابعة القراءة"** الذي يفتح `PDFReaderView` مباشرة من آخر صفحة.
- عرض سجل جلسات القراءة والملاحظات/الاقتباسات المرتبطة بالكتاب والهدف.

### 2.3 وحدة التقويم والمخطط اليومي (`Calendar` + `Daily Planner`) (P2)
- **عرض التقويم الموحد:** نقاط ملونة لكل يوم تمثل (المهام، العادات، الالتزامات المالية، النوم) مع بطاقة تفاصيل اليوم عند النقر (تعميم نموذج `macOSInteractiveCalendarCard` على iPhone وiPad).
- **المخطط اليومي (Daily Planner):** خط زمني بالساعات (06:00 – 23:00) يوظف `TaskPlanMetaStore.estimatedMinutes` و`reminderMinutes` و`Habit.reminderMinutes` و`Routine` لترتيب كتل الوقت اليومية.

### 2.4 ترقية المراجعة الأسبوعية (`WeeklyReviewView`) (P2)
- تحويل بطاقة `weeklyReviewCard` البسيطة إلى معالج خطوة-بخطوة (4 خطوات):
  1. **ملخص الأسبوع:** إنجاز العادات والمهام + متوسط النوم + صافي التدفق المالي.
  2. **ما تعثّر ولماذا:** العادات المتأخرة والمهام المرحّلة مع خيار إعادة الجدولة أو التفعيل في وضع اليوم المزدحم.
  3. **تقدم الأهداف والكتب:** مراجعة الأهداف النشطة والكتب المقروءة.
  4. **أولويات الأسبوع القادم:** تثبيت أهم 3 مهام/عادات للأسبوع الجديد.

### 2.5 تجربة iPad وmacOS المتقدمة (P2/P3)
- **iPad:** تفعيل `NavigationSplitView` بثلاثة أعمدة + دعم Drag & Drop للمهام على المخطط اليومي + `Inspector` جانبي.
- **macOS:** إضافة `Command Palette (⌘K)` للبحث والقفز السريع + نوافذ مستقلة (`WindowGroup`) لقارئ PDF ومؤقت التركيز.
