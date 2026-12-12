# Personal OS 2 — Today Page Regression Audit
## تدقيق التراجع في صفحة «اليوم» (قبل Phase 5B مقابل بعد Phase 5B)

- **المسار:** `/Users/ahmed/Documents/untitled folder/app Project`
- **المرجع الأساسي:** نسخة `Git HEAD` قبل تعديلات Phase 5B (`DashboardView.swift`، `TodayHeroCard.swift`، `TodayFocusCard.swift`) مقارنةً بالنسخة الحالية بعد Phase 5B.

---

## 1. ملخص الجرد الرقمي

| الفئة | العدد |
| --- | ---: |
| إجمالي الميزات والتفاعلات التي كانت موجودة قبل Phase 5B | **24** |
| الميزات المفقودة تمامًا بعد Phase 5B | **11** |
| الميزات المعطّلة / المكسورة بعد Phase 5B | **3** |
| الميزات التي تغيّر مكانها أو شكلها | **5** |
| الميزات التي بقيت سليمة دون تراجع | **5** |

---

## 2. الميزات المعطّلة / المكسورة (3)

1. **تعطّل فتح قائمة الأذكار (`AdhkarView`) عند التفاعل مع عادة الأذكار:**
   - **السبب:** استبدال `HabitCheckControl(habit:done:day:onStartTimer:)` بـ `CompletionButton` يستدعي `ActivityProgressEngine.toggleHabit` مباشرة في `DashboardPrioritiesCard` و`DashboardView`.
   - **الأثر:** الضغط على عادة أذكار في صفحة اليوم كان يعلّمها منجزة مباشرة دون فتح `AdhkarView` أو عدّاد الأذكار.
2. **تعطّل عدّاد العادات (`+1` / `CountRingButton` / قائمة `-1` وتصفير) ومؤقت التركيز (`FocusTimerView`) للعادة الزمنية:**
   - **السبب:** نفس استبدال `HabitCheckControl` بـ `CompletionButton` عام.
3. **تحوّل الإضافة السريعة للمهام (`.dashboardQuickTaskRequested`) من حقل مضمّن إلى Sheet كامل:**
   - **السبب:** إزالة `showsQuickAdd` و`quickTaskRow` من `DashboardView` وربط الإشعار بفتح `AddEditTaskView`.

---

## 3. الميزات المفقودة تمامًا (11)

1. **قائمة مهام اليوم الكاملة (`focusTasks` = المتأخرة + مهام اليوم):** مع الحقل المضمن للإضافة السريعة (`quickTaskRow`)، وطي/توسيع المهام المكتملة (`expandsDoneTasks`)، ووقت الإنجاز (`completedAt`)، وقائمة التثبيت/الإزالة من الأولويات.
2. **قائمة عادات اليوم الكاملة (`scheduledHabits`):** مع شارة وقت التذكير (`habitTimeBadge`)، الإشارة (`cue`)، تصويت الهوية (`identity`)، طي/توسيع المكتملة (`expandsDoneHabits`)، وقائمة التثبيت في الأولويات.
3. **زر تعويض العادة المتأخرة («عوّض»):** عند كون العادة معرضة للخطر (`isAtRisk`) وتوفر `lastMissedScheduledDay`.
4. **إكمال المهام المرتبطة بالهدف مباشرًة داخل بطاقة الهدف (`GoalRunway`):** (1 على iPhone / 3 على macOS).
5. **رسم إيقاع الأسبوع للـ 7 أيام (`weeklyRhythm`) ونسبة الإنجاز الأسبوعية.**
6. **بطاقة/بلاطة المواعيد النهائية (`deadlinesTile` / `upcomingDeadlinesSection`):** عرض عدد المهام المتأخرة والقادمة وأقربها.
7. **مؤشر الزخم (`avgMomentumScore/100`) وشريط النبضات ذو الـ 8 مقاطع في شريط القياس على macOS.**
8. **بطاقة المكافآت والحديقة الافتراضية (`rewardSummaryCard` / `GardenStage`) على macOS.**
9. **زر إضافة الدخل السريع (`+ دخل`) في بطاقة المالية** بجانب زر المصروف (`- مصروف`).
10. **قائمة `+` لاختيار «مهمة أولوية» أو «عادة أولوية» وخيار «إزالة من الأولويات»** في بطاقة الأولويات.
11. **خطوات الإرشاد الثلاث («كيف تعمل اللوحة»)** في شاشة البداية الفارغة.

---

## 4. الميزات التي تغيّر مكانها أو شكلها (5)

1. **زر الإعدادات على iPhone:** انتقل من `iPhoneTopIsland` العائمة إلى داخل `DashboardHeaderView`.
2. **حلقة الإنجاز الموحدة (`TodayHeroCard` / `iPhoneDayDeck`):** استُبدلت بثلاثة مؤشرات تقدم منفصلة (`العادات`، `المهام`، `الخطة اليومية`) لمنع دمج نسب غير متجانسة.
3. **صف `NextBestAction`:** استُبدل ببطاقة `PrimaryRecommendationCard` المرتبطة بـ `RecommendationAggregator` و`IntelligencePresentationStore`.
4. **بطاقة الأولويات والتنفيذ:** دُمجتا في Phase 5B ضمن 3 عناصر فقط؛ أُعيد فصلهما الآن مع إبقاء بطاقة الأولويات الثلاث وإعادة `DashboardExecutionCard` الكاملة.
5. **`MacInspectorShell`:** أُضيف لمعاينة الأولويات والتوصيات والمهام والعادات على macOS (وطُوّر الآن ليدعم فتح `AdhkarView` و`FocusTimerView`).
