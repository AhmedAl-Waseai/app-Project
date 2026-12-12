# PERSONAL OS 2 — PHASE 4A: PRODUCT & UI AUDIT
## التدقيق الشامل للمنتج والواجهات الحالية (macOS + iPhone)

**المشروع:** Personal OS 2  
**نطاق الوثيقة:** فحص الوضع الفعلي للشاشات والوحدات ونظام التصميم والتنقل قبل إعادة الهندسة البصرية والتجريبية  
**المرجع:** الكود الفعلي في `/Users/ahmed/Documents/untitled folder/app Project` + تقارير المراحل 1–3  
**التاريخ:** 2026-12-10

---

## 1. ملخص تنفيذي وتصحيح التصورات القديمة

بعد فحص الكود الفعلي الحالي وإعدادات المشروع (`app Project.xcodeproj/project.xcproj`)، تبيّن أن التطبيق نضج معمارياً بشكل كبير بعد إتمام المراحل 1 و2 و3، لكنه يعاني من **انفصال واضح بين قوة المحركات الخلفية وتشتت تجربة الاستخدام الأمامية**:

1. **البيئة التقنية الفعلية:**
   - `MACOSX_DEPLOYMENT_TARGET = 27.0`
   - `IPHONEOS_DEPLOYMENT_TARGET = 27.0` (وعلى مستوى المشروع `27.2`)
   - يعتمد `AppRootView.swift` بالفعل على واجهات حديثة (`#available(iOS 26.0, *)` لـ `.tabBarMinimizeBehavior(.onScrollDown)` و`.glassEffect(...)`، و`#available(iOS 27.0, *)` لـ `Tab(..., role: .prominent)`).
2. **تصحيح فجوات التقارير القديمة (Phase 0):**
   - وحدات كانت تُعدّ مفقودة سابقاً أصبحت موجودة فعلياً في الكود، مثل: `MyLibraryView.swift`، `AnalyticsCenterView.swift`، `DailyPlannerView.swift`، `WellbeingCenterView.swift`، `CollectionsView.swift`، و`BackupService` (وصل إلى `AppSchemaV10` / Backup v10).
   - **لكن** هذه الوحدات الحديثة محبوسة غالباً داخل **نوافذ منبثقة (Sheets)** تنفتح من `DashboardView` أو `HabitsView` أو `DailyTasksView` ولا تملك حضوراً واضحاً في هيكل التنقل الرئيسي.
3. **المشكلة الجوهرية في الواجهة الحالية:**
   - شريط التنقل الرئيسي (`AppSection`) يعرض 6 أقسام: `dashboard` (الرئيسية)، `tasks` (المهام)، `habits` (العادات)، `finance` (المالية)، `sleep` (النوم)، `goals` (الأهداف).
   - على **iPhone**: يظهر أول 3 أقسام فقط في `TabView` مع زر `more` للتبديل إلى الأقسام الثلاثة الأخرى (`overflowIOSSections`)، بينما تبقى 5 مراكز كبرى (المخطط اليومي، مركز التحليلات، مكتبتي، مركز التعافي والتركيز، المجموعات) مخفية داخل بطاقات `DashboardView`.
   - على **macOS**: رغم وجود تعليق برمجي يشير إلى `NavigationSplitView`، يستخدم `AppRootView.swift` فعلياً `HStack` مخصصاً يحتوي على شريط جانبي زمردي (`macSidebarRail` بعرض 72pt أو 216pt) + `macIntegratedTopBar` + `NavigationStack` واحد، بينما تضطر شاشات مثل `HabitsView` و`DailyTasksView` و`GoalsView` لبناء تقسيم ثنائي داخلي خاص بها (`MacWorkspaceSizeClass` + Inspector).
   - شاشة `DashboardView.swift` ضخمة جداً (~179KB) وتحاول استيعاب كل شيء: من الترحيب والملخص الصباحي إلى التقويم التفاعلي، مصفوفة النقاط متعددة المجالات، المالية، النوم، الأهداف، والمراكز الخمسة المنبثقة.

---

## 2. جدول التدقيق الشامل لجميع الوحدات والشاشات

| الوحدة | الوظيفة | المستخدم المستهدف / الحالة | الشاشة الحالية ونقطة الدخول | المميزات الحالية | النواقص والفجوات | التكامل الحالي مع بقية النظام | الأهمية الاستراتيجية | تكرار الاستخدام | المنصة |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **لوحة التحكم (Dashboard)** | مركز القيادة اليومي وتوجيه الانتباه | جميع المستخدمين عند فتح التطبيق | `DashboardView.swift` (القسم الأول في `AppSection.dashboard`) | على iPhone: ترحيب، بطاقة اليوم المزدحم، المراجعة الأسبوعية، كومة اليوم، الأولويات، التنفيذ السريع، ملخص المالية والنوم والأهداف، وأزرار فتح 5 مراكز. على Mac: Bento Studio من 3 أعمدة مع شريط قياس وتقويم شهري. | تضخم الملف (~179KB)، ازدحام معرفي على iPhone، تكديس بطاقات غير متوازن، الاعتماد على فتح 5 مراكز كبرى كـ Sheets بدلاً من مسارات تنقل واضحة. | متصلة بـ `IntelligencePresentationStore` وجميع الاستعلامات (`Habit`, `DailyTask`, `Goal`, `SleepLog`, `FinanceTransaction`). | عالية جداً (الواجهة الأولى) | يومي / متعدد المرات | iPhone + macOS + Widgets |
| **المخطط اليومي والتقويم (Planner & Calendar)** | تنسيق الكتل الزمنية (Time-Blocking) والتقويم الموحد متعدد المجالات | المستخدم المخطط ليومه وأسبوعه | `DailyPlannerView.swift` (مخفي كـ Sheet من `DashboardView` و`DailyTasksView`) | وضعان: المخطط اليومي + التقويم الموحد، كشف التعارضات الزمنية، وضع اليوم المزدحم، قائمة انتظار العناصر غير المجدولة، منتقي الأوقات السريعة. | **غير موجود في التنقل الرئيسي**؛ صعوبة التخطيط السريع على Mac بدون دعم السحب والإفلات الكامل (Drag & Drop) أو عرض أسبوعي حقيقي. | متصل بـ `DailyPlannerEngine`، `IntelligencePresentationStore`، تذكيرات المهام والعادات، والتزامات المالية والنوم. | جوهرية (محور Personal OS 2) | يومي | iPhone + macOS (داخل Sheet حالياً) |
| **المهام اليومية (Daily Tasks)** | إدارة المهام، التأجيل، المواعيد، والمهام الفرعية | إدارة التنفيذ اليومي والمشاريع الصغيرة | `DailyTasksView.swift` (`AppSection.tasks`) + `AddEditTaskView.swift` | نطاقات: اليوم، المتأخرة، القادمة، المكتملة، الكل؛ إضافة سريعة مضمنة، بحث، فلترة حسب الهدف أو المجموعة؛ على Mac: جدول + Inspector جانبي. | التداخل البصري بين المهام والمخطط اليومي؛ تحتاج شاشة Mac إلى تفاعلات أسرع (اختصارات لوحة مفاتيح، تحرير مضمن في الصفوف). | متصلة بـ `ActivityProgressEngine`، `DomainRelationshipService`، `GoalTaskLink`، `TaskIntelligencePersistence`. | عالية جداً | يومي | iPhone + macOS + MenuBar + Widgets |
| **العادات والروتين (Habits & Routines)** | بناء العادات اليومية، التعافي من الانقطاع، والروتين المتسلسل | بناء الاستمرارية دون إرهاق | `HabitsView.swift` (`AppSection.habits`) + `RoutinesWorkspaceView.swift` + 9 شاشات فرعية | عرض الخط الزمني والقائمة، محول العادات/الروتين، دعم القراءة PDF، الأذكار، مؤقت التركيز، SOS للعادات السلبية، 9 حالات للتعافي (`HabitRecoveryCoordinator`). | **اعتماد مفرط على Sheets** (تعديل، تقرير، سجل، تقويم، قارئ PDF، أذكار، SOS)؛ تضارب الانتباه بين وضع العادات ووضع الروتين. | متصلة بـ `HabitSmartEngine`، `HabitRecoveryEngine`، `ActivityProgressEngine`، `HabitRecoveryCoordinator`. | عالية جداً | يومي | iPhone + macOS + MenuBar + Widgets |
| **الأهداف (Goals)** | تحديد الأهداف بعيدة المدى، المعالم، ومتابعة التقدم | التخطيط الاستراتيجي وربط التنفيذ بالمعنى | `GoalsView.swift` (`AppSection.goals`) + `GoalDetailView.swift` + `GoalEditorView.swift` | على iPhone: خط زمني أفقي + فلاتر إحصائية + بانر تفكيك ذكي؛ على Mac: خط زمني بصري + `GoalInspectorPane`. | صعوبة رؤية المساهمة الأسبوعية التراكمية؛ ربط المهام والعادات والمكتبة والمالية بالهدف متفرق عبر عدة شاشات. | متصلة بـ `GoalIntelligenceEngine`، `GoalTaskLink`، `DomainRelationshipService`، والملفات/المكتبة/المالية. | عالية | أسبوعي / يومي | iPhone + macOS + Widgets |
| **النوم والتعافي (Sleep)** | تتبع النوم، الانتظام، منبه التحدي، والربط بالصحة | تحسين جودة النوم والالتزام بجدول الاستيقاظ | `SleepView.swift` (`AppSection.sleep`) + `SleepChartsView.swift` + محررات النوم ومنبه التحدي | بطاقة الليلة الماضية بحلقة تقدم، شبكة مؤشرات، منبه التحدي الذكي (سهل/متوسط/تحدٍ)، تحليلات وصفية، عادات مرتبطة، Apple HealthKit. | تشغل خانة مستقلة في `TabView` / Sidebar رغم أن استخدامها الفعلي يتركز صباحاً ومساءً؛ على Mac عرض Apple Health غير متاح عملياً في غياب Watch/iPhone sync. | متصلة بـ `SleepAnalyticsService`، `SleepInsightsEngine`، `ActivityProgressEngine`، `SleepHabitLink`. | متوسطة–عالية | يومي (صباح/مساء) | iPhone + macOS |
| **المالية الشخصية (Finance)** | تتبع الدخل والمصروفات والالتزامات والديون والادخار | إدارة التدفق المالي والخصوصية | `FinanceView.swift` (`AppSection.finance`) + 11 شاشة/Sheet متخصصة | إدخال سريع ذكي، تقارير شهرية، قواعد متكررة، ديون، أهداف ادخار، التزامات، قفل بالبصمة (`LocalAuthentication`) وإخفاء الأرقام. | واجهة ثقيلة نسبياً وكثيرة الـ Sheets (11 نافذة فرعية)؛ تحتاج تجربة Mac إلى عرض جدولي مالي واسع مع تقارير مقارنة واضحة. | متصلة بـ `FinanceAnalyticsEngine`، `FinanceExpansionEngine`، التزامات التقويم، والأهداف الادخارية. | عالية (مساحة متخصصة) | يومي / أسبوعي | iPhone + macOS |
| **مركز التحليلات والمراجعة (Analytics & Weekly Review)** | قياس الأداء الشامل والمراجعة الأسبوعية/الشهرية | التأمل الأسبوعي واتخاذ القرار | `AnalyticsCenterView.swift` (مخفي كـ Sheet من `DashboardView`) | اختيار النطاق (يوم، أسبوع، شهر، سنة، مخصص)، شبكة 6 مجالات، اقتراحات غير تلقائية، محرر مراجعة الفترة. | معزول كـ Sheet فقط؛ لا يبرز نتائج `WeeklyReviewEngine` الغنية بشكل تفاعلي متدرج؛ يفتقر للرسوم البيانية المقارنة عبر الأسابيع. | متصل بـ `AnalyticsCenterEngine`، `WeeklyReviewEngine`، `IntelligencePresentationStore`. | عالية جداً | أسبوعي / شهري | iPhone + macOS (داخل Sheet حالياً) |
| **مكتبتي والمعرفة (Library & Learning)** | إدارة الكتب (ورقية وPDF)، الدورات، المهارات، والاقتباسات | المتعلم والقارئ وباني المعرفة | `MyLibraryView.swift` (مخفي كـ Sheet من `DashboardView` و`HabitsView`) + `PDFBookReaderView.swift` | 3 تبويبات: الكتب، الدورات والمهارات، المعرفة والاقتباسات؛ تسجيل جلسات قراءة؛ ربط بعادات القراءة والأهداف؛ بحث ووسوم. | مدفونة داخل Dashboard بدون مدخل مباشر في مساحات العمل؛ قارئ PDF منفصل داخل مجلد `Habits`؛ غياب عرض شبكة أغلفة الكتب على Mac. | متصلة بـ `LearningKnowledgeStore`، `LibraryPersistence`، `ActivityProgressEngine`. | متوسطة–عالية | يومي / أسبوعي | iPhone + macOS + Widgets |
| **مركز التعافي والتركيز (Wellbeing & Focus)** | جلسات التركيز العميق، التعافي اللطيف، الأذكار، وأنماط النوم-العادة | تنظيم الطاقة الذهنية وتجنب الاحتراق | `WellbeingCenterView.swift` (مخفي كـ Sheet من `DashboardView`) + `FocusTimerView.swift` + `AdhkarView.swift` | مؤقت 15/25/45/60 دقيقة، إحصاءات التعافي، ربط أنماط النوم بالعادات، دخول سريع للأذكار. | تشتت بين `WellbeingCenterView` و`FocusTimerView` (داخل `Habits`) و`SleepView`؛ غياب مؤقت عائم مستمر (Live/Persistent Focus Session) عبر التطبيق. | متصل بـ `WellbeingIntelligenceEngine`، `ActivityProgressEngine`، `HabitRecoveryCoordinator`. | عالية | يومي | iPhone + macOS + Widgets |
| **المجموعات والأصول (Collections)** | حفظ وتنظيم الروابط والأفكار والقوالب المرتبطة بالأهداف | أرشيف الموارد الشخصية | `CollectionsView.swift` (مخفي كـ Sheet من `DashboardView`) | إنشاء مجموعات مصنفة، ربط بالأهداف، بحث، إضافة عناصر/روابط. | تجربة بسيطة جداً أشبه بقائمة مؤقتة؛ تحتاج دمجاً أفضل كـ Workspace أو ضمن المكتبة والأهداف دون تشتيت التنقل. | متصل بـ `CollectionsStore` و`Goal` و`BackupService`. | متوسطة | أسبوعي / عند الحاجة | iPhone + macOS (داخل Sheet حالياً) |
| **الإدخال السريع (Quick Capture)** | التقاط ذكي فوري للمهام والعادات والمالية والنوم | الإدخال في أقل من 5 ثوانٍ | `QuickComposerOverlay.swift` (زر `+` البارز على iPhone، و`⌘N` على Mac) + `CaptureParser.swift` | تحليل نصي ذكي يفرّق بين مهمة وعادة ومعاملة مالية ونوم، مع اختصار لوحة مفاتيح على Mac. | يحتاج إظهار المعاينة المهيكلة (Parsed Chips) بوضوح أكبر قبل الحفظ، ودعم إضافة سريعة لوقت التخطيط (Time Block). | متصل بـ `CaptureParser` وجميع محركات الإنشاء. | عالية جداً | يومي (متكرر) | iPhone + macOS |
| **الإعدادات والنسخ الاحتياطي والمظهر** | تخصيص الثيمات، اللغة، الخصوصية، الإشعارات، والنسخ الاحتياطي | ضبط النظام وحماية البيانات | `SettingsView.swift` + `AppearanceCustomizationView.swift` + `VisualThemePicker.swift` | 3 ثيمات (`Classic`, `Frost`, `Aurora`)، هويات لونية، تخطيط عمودين على Mac (>=900pt)، قفل المالية، خصوصية التعافي، نسخ احتياطي JSON v10. | غياب تنبيهات فورية واضحة لسلامة النسخ الاحتياطي أو تاريخ آخر نسخة؛ واجهة التخصيص متفرقة قليلاً بين الإعدادات و`AppearanceCustomizationView`. | متصل بـ `AppTheme`، `BackupService` (v10)، `WidgetSync`، `HabitReminder`. | أساسية (داعمة) | عند الحاجة | iPhone + macOS |
| **الإضافة والودجت والاختصارات (Widgets, MenuBar, AppIntents)** | التفاعل السريع خارج التطبيق الرئيسي | الإنجاز السريع والمراقبة الصامتة | `PersonalOSWidgets/` (5 ودجتس) + `MenuBarHabitsView` (Mac) + `PersonalOSIntents.swift` | ودجت اليوم، المهام، الأهداف، القراءة، الأذكار؛ شريط قوائم Mac للعادات؛ اختصارات Siri/Spotlight. | الودجت لا يعرض حالة المخطط اليومي (`DailyPlannerEngine`) أو التوصية الأساسية الموحدة بعد. | متصل بـ `WidgetSync` و`AppSettingsKeys`. | مساعدة عالية القيمة | يومي | iOS Widgets + macOS MenuBar |

---

## 3. التشخيص المعماري لفجوات التجربة الحالية

1. **فجوة القابلية للاكتشاف (Discoverability Gap):**
   - خمسة مراكز مبنية بالكامل ومربوطة بالمحركات الذكية (`DailyPlannerView`، `AnalyticsCenterView`، `MyLibraryView`، `WellbeingCenterView`، `CollectionsView`) لا تظهر في شريط التنقل، ولا يمكن الوصول إليها إلا عبر بطاقات محددة في `DashboardView` أو أزرار ثانوية.
2. **فجوة التنقل على iPhone (`more` Overflow Anti-Pattern):**
   - وضع 3 أقسام فقط ثم زر `more` يبدّل شريط التبويب ديناميكياً يربك الذاكرة العضلية للمستخدم (Muscle Memory)؛ فالمستخدم لا يتذكر هل "الأهداف" أم "النوم" في الشريط الأول أم الثاني.
3. **فجوة الهوية الأصلية لـ macOS:**
   - وجود `NavigationStack` وحيد داخل `HStack` مخصص مع شريط جانبي ثابت يحرم التطبيق على macOS من سلوك `NavigationSplitView` الأصلي، كما يجعل الشاشات المخصصة مثل `DailyPlannerView` و`AnalyticsCenterView` تفتح كـ Sheets ضيقة بدلاً من استغلال مساحة الشاشة الواسعة.
4. **فجوة كثافة لوحة التحكم (`DashboardView` Overload):**
   - تحميل `DashboardView` بمهام الإدارة اليومية، المالية، النوم، الأهداف، التقويم الشهري، والمراجعة الأسبوعية معاً يحولها من "مركز قيادة واضح" إلى "صفحة طويلة مزدحمة".

---

## 4. تصنيف الوحدات إلى طبقات المنتج الخمس (Product Layers)

لضمان انتقال سلس إلى المرحلة `4B` (هندسة المعلومات)، تم تصنيف كل وحدة في التطبيق ضمن الطبقات الخمس المعتمدة:

1. **Core Experiences (التجارب الأساسية اليومية):**
   - اليوم / مركز القيادة (`DashboardView` المحدّث كـ Today Hub).
   - المهام اليومية (`DailyTasksView`).
   - العادات والروتين (`HabitsView` + `RoutinesWorkspaceView`).
   - الإدخال السريع الذكي (`QuickComposerOverlay`).
2. **Planning Experiences (تجارب التخطيط والزمن):**
   - المخطط اليومي بالكتل الزمنية (`DailyPlannerView` — Timeline).
   - التقويم الموحد متعدد المجالات (`DailyPlannerView` — Unified Calendar).
   - الأهداف بعيدة المدى ومعالمها (`GoalsView`).
3. **Progress & Intelligence (التقدم والذكاء والمراجعة):**
   - مركز التحليلات والمراجعة الأسبوعية/الشهرية (`AnalyticsCenterView` + `WeeklyReviewEngine`).
   - طبقة التوصيات الموحدة (`RecommendationAggregator` — بحد أقصى 3 توصيات وواحدة أساسية فقط).
4. **Specialized Workspaces (مساحات العمل المتخصصة):**
   - النوم والتعافي (`SleepView`).
   - المالية الشخصية (`FinanceView`).
   - مكتبتي والمعرفة والتعلم (`MyLibraryView` + `PDFBookReaderView`).
   - مركز التركيز والتعافي والذكر (`WellbeingCenterView` + `FocusTimerView` + `AdhkarView`).
   - المجموعات والأصول (`CollectionsView`).
5. **System & Settings (النظام والإعدادات):**
   - الإعدادات، المظهر والثيمات، الخصوصية، ساعات الهدوء، والنسخ الاحتياطي v10 (`SettingsView` + `AppearanceCustomizationView`).
   - الودجت وشريط القوائم على Mac (`PersonalOSWidgets` + `MenuBarHabitsView`).

---

## 5. مخرجات المرحلة 4A والانتقال إلى 4B

- تم تثبيت الجرد الدقيق لجميع الشاشات الفعلية ونقاط الضعف.
- **القرار الحاسم للانتقال إلى `4B`:** يجب إعادة هيكلة التنقل بحيث تخرج وحدات التخطيط والتحليلات من كونها Sheets مخفية، ويُزال نمط `more` المربك على iPhone، وتُمنح مساحات العمل المتخصصة منزلاً منظماً ("مساحات العمل / More Hub" على iPhone، ومجموعات Sidebar أصلية على macOS).
