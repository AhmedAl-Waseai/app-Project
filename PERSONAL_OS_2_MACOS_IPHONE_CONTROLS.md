# Personal OS 2 — مقارنة وتوحيد عناصر التحكم بين macOS وiPhone

## 1. فلسفة المنصتين في Personal OS 2

| المعيار | iPhone (iOS) | macOS |
|---|---|---|
| **نمط التنقل الرئيسي** | 4 تبويبات (`TabView` / `iPhoneBottomTabBar`) + زر `+` عائم | `NavigationSplitView` مع شريط جانبي (`macSidebarList`) |
| **الحد الأدنى لمساحة التفاعل** | **`44 × 44 pt`** وفق إرشادات Apple HIG | **`28–36 pt`** مع دعم مؤشر الفأرة، التمرير، و`.help()` |
| **التلميحات (`Tooltips`)** | غير ظاهرة بصريًا؛ الاعتماد على وضوح النص و`accessibilityLabel` | إلزامية via `.help(...)` لجميع الأزرار الأيقونية والمختصرة |
| **اختصارات لوحة المفاتيح** | غير أساسية (باستثناء لوحات المفاتيح الخارجية) | مدعومة عبر `PersonalOSApp` (`⌘N` للإدخال السريع، `⌘,` للإعدادات، إلخ) |
| **شريط الأدوات (`Toolbar`)** | مضغوط في الرأس العلوي (`iPhoneTopBar`) | `.toolbar` أعلى نافذة التفاصيل — يجب تجنب تكرار أزراره داخل المحتوى |

---

## 2. الفروقات الفعلية المرصودة ومعالجتها

### أ. أهداف اللمس على iPhone
تم رصد عدة عناصر تقل عن `44pt` على iPhone وجرى رفعها شرطيًا عبر `#if os(iOS)` (أو توحيدها بذكاء):
- `DashboardHeaderView`: أزرار السلاسل، «مزدحم»، الإعدادات (`36x36` ← `44x44`)، وشرائح الإضافة السريعة (`34` ← `44`).
- `DashboardPrioritiesCard`: زر `+` (`28x28` ← `44x44`) وزر «المخطط».
- `DashboardProgressGlimpses`: أزرار «الأهداف»، «إضافة هدف»، «تسجيل»، «عرض»، «مصروف»، وأزرار البطاقة التكيفية.
- `PrimaryRecommendationCard`: زر الإغلاق `xmark` (`28x28` ← `44x44`) وزر الإجراء (`36` ← `44`).
- `DashboardView.quickSpacesCard` و`weeklyReviewBanner`: رفع الارتفاع الأدنى إلى `44pt` على iPhone.
- `HabitsView` و`SleepView` و`FinanceView`: توسيع أزرار الرأس والفلاتر على iOS.

### ب. إزالة التكرار على macOS
- **`FinanceView`:** إزالة تكرار زر «التقرير الشهري» من `primaryActionsHeader` على macOS والاكتفاء بزر `.toolbar` وبطاقة الملخص.
- **`SleepView`:** إزالة تكرار أزرار التقرير/الجدول/التسجيل من `macOSHeaderStrip` على macOS والاكتفاء بشريط الأدوات `.toolbar`.
- **`HabitsView`:** إبقاء أزرار `.toolbar` منظمة مع `.help()` واضح وإزالة تكرار زر التقرير داخل المحتوى على macOS.

### ج. التوجيه والتنقل الموحد
- يبقى التنقل على iPhone عبر `AppTab` والتبويبات الأربعة، وعلى macOS عبر `NavigationSplitView` و`AppSection`.
- فتح أي مساحة من `WorkspacesHubView` أو `DashboardView.quickSpacesCard` يستخدم مسار التنقل الداخلي المعتمد دون فتح روابط خارجية.
