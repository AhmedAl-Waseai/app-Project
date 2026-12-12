# Personal OS 2 — Adhkar Interaction Restoration
## استعادة تفاعل قائمة الأذكار في صفحة «اليوم»

- **الأولوية:** عالية جدًا.
- **الملفات المعنية:**
  - `Features/Habits/HabitCheckControl.swift`
  - `Features/Habits/AdhkarView.swift`
  - `Features/Dashboard/Components/DashboardPrioritiesCard.swift`
  - `Features/Dashboard/Components/DashboardExecutionCard.swift`
  - `Features/Dashboard/DashboardView.swift`

---

## 1. سبب الاختفاء

في النسخة السابقة، كانت جميع صفوف العادات في صفحة «اليوم» (`priorityHabitRow` و`iPhoneHabitRow` و`dashboardHabitRow`) تعتمد على `HabitCheckControl(habit:done:day:onStartTimer:)`.
داخل `HabitCheckControl`:
- يتحقق من `isAdhkarHabit`:
  `HabitSmartPersistence.profile(for: habit.id).executionMode == .adhkar || AdhkarPeriod.isAdhkarHabit(name: habit.name)`
- إذا كانت العادة عادة أذكار وغير منجزة (`isAdhkarHabit && !done`)، فإن النقر على زر الإنجاز يفتح `AdhkarView(initialPeriod:linkedHabit:linkedDay:)` في Sheet دون استدعاء `toggleHabit`.

أثناء Phase 5B، استُبدلت صفوف العادات في `DashboardPrioritiesCard` بـ `CompletionButton` يستدعي `ActivityProgressEngine.toggleHabit` مباشرة، مما ألغى ظهور قائمة الأذكار.

---

## 2. الإصلاح المنفّذ

1. **في `DashboardPrioritiesCard.swift`:**
   - تمرير `habitLookup: (UUID) -> Habit?` و`today: DayKey` و`onStartHabitTimer: (Habit) -> Void`.
   - عندما يكون العنصر `.habit` ويتوفر نموذج `Habit`، تُعرض `HabitCheckControl(habit:done:day:onStartTimer:)` بدل `CompletionButton` العام.
2. **في `DashboardExecutionCard.swift`:**
   - استخدام `HabitCheckControl(habit:done:day:onStartTimer:)` في كل صف من صفوف «عادات اليوم».
3. **في `DashboardView.swift`:**
   - عند النقر على عادة أذكار غير منجزة من أولويات اليوم أو عبر `MacInspectorShell` على macOS، يُعرض زر أساسي بعنوان «فتح قائمة الأذكار» (`sheet = .adhkar(habit)`) يفتح `AdhkarView` مباشرة.

---

## 3. ضمانات السلامة ومنع التكرار

- **لا إكمال مبكر عند الفتح:** مجرد فتح `AdhkarView` لا يبدّل حالة العادة (`habit.isCompleted(on:)` يبقى `false`)، ولا ينشئ `ActivityEvent`، ولا يمنح XP.
- **حفظ التقدم والاختتام الصحيح:** يتم تسجيل الإنجاز و`ActivityEvent` والـ XP فقط عند إكمال الأذكار عبر `AdhkarView.tapCounter(for:)` أو زر الإتمام السفلي (`completeLinkedHabit` المحمي بشرط `!habit.isCompleted(on: linkedDay)`).
- **الحفاظ على السجل والإعدادات:** `AdhkarHistoryStore` و`AdhkarProgressStore` و`AdhkarReminderService` وإعدادات الإشعارات لم تُمس.
- **نطاق الظهور:** تظهر قائمة الأذكار فقط للعادات المصنّفة `.adhkar` أو المطابقة لـ `AdhkarPeriod.isAdhkarHabit(name:)` عند عدم إكمالها بعد.
